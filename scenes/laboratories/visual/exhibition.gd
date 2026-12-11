extends Node3D
## Traversable artwork exhibition. Presentation-only motion is explicitly replaceable
## by mission 001 snapshots; habitat and machinery events go through the shared envelope.
signal environment_changed(environment_id: String)
signal exhibition_ready
const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const EnvironmentStreamer = preload("res://presentation/layered/environment_streamer.gd")
const InspectionEnvironment = preload("res://presentation/layered/inspection_environment.gd")
const SpatialFX = preload("res://presentation/fx/spatial_fx.gd")
const SurveyTug = preload("res://presentation/exhibition/survey_tug.gd")
const SURVEY_TUG_ENVIRONMENT: String = "es:orbital_approach"
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
const PreviewActor = preload("res://presentation/exhibition/exhibition_actor.gd")
const SnapshotInterpolator = preload("res://presentation/layered/snapshot_interpolator.gd")
const MockAdapter = preload("res://presentation/exhibition/mock_snapshot_adapter.gd")
const ManifestPreflight = preload("res://presentation/exhibition/manifest_preflight.gd")
const CATALOGUE: String = "res://content/architecture/catalogue.json"
const QUALITY_NAMES := ["performance","balanced","full"]
const DEBUG_NAMES := ["lit","albedo","normal","emissive","depth","alpha","roughness","ao","material"]
const DEBUG_LABELS := ["Lit","Source colour","Normal data","Emission response","Depth data","Alpha coverage","Roughness data","AO data","Material data"]
const FX_KINDS := ["dust","steam","smoke","sparks","arc","thruster","plasma","debris","hologram","distortion"]
const CREAM := Color("#e8dfce")
const MUTED := Color("#aba99d")
const AMBER := Color("#dcb57c")
const TEAL := Color("#8cbbb8")

var compositor: Node3D
var streamer: Node
var _request_results: Dictionary = {}
var _capture_started: bool = false
var _telemetry_context: Dictionary = {}
var spatial_fx: Node3D
var survey_tug: Node3D
var _survey_tug_source_mode: String = "retired"
var telemetry: Node
var actor: Node3D
var camera: Camera3D
var mock: RefCounted
var world_environment: WorldEnvironment
var current_manifest: Dictionary = {}
var catalogue: Array = []
var selected_index: int = 0
var ready_ok: bool = false
var quality: String = "balanced"
var paused: bool = false
var camera_pan := Vector2.ZERO
var _ambient: float = .42
var _zoom: float = 1.08
var _clock: float = 0.0
var _ui_clock: float = 0.0
var _transition_busy: bool = false
var _lights: Array[OmniLight3D] = []
var _light_root: Node3D
var _survey_light: OmniLight3D
var _survey_enabled: bool = true
var _pointer_light: bool = true
var _effects_enabled: bool = true
var _ui: CanvasLayer
var _chrome: Control
var _lab: PanelContainer
var _lab_content: VBoxContainer
var _layer_controls: VBoxContainer
var _stats_label: Label
var _place_label: Label
var _description: Label
var _place_number: Label
var _status: Label
var _fade: ColorRect
var _file_dialog: FileDialog
var _quality_selector: OptionButton
var _environment_selector: OptionButton
var _debug_selector: OptionButton
var _inspection_note: Label
var _inspection_view: String = "lit"
var _inspection_actor_visible: bool = true
var _inspection_environment = InspectionEnvironment.new()

func _ready() -> void:
	name = "EntropyVisualExhibition"
	_build_world()
	_build_interface()
	mock = MockAdapter.new()
	if not FileAccess.file_exists(CATALOGUE):
		_fail("Environment plates have not been built. See presentation/exhibition/README.md for the foundry command.")
		exhibition_ready.emit()
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOGUE))
	var catalogue_report: Dictionary = ManifestPreflight.inspect_catalogue(parsed)
	if not catalogue_report.ok:
		_fail("The environment catalogue was rejected: " + str(catalogue_report.errors))
		exhibition_ready.emit()
		return
	catalogue = parsed.environments
	for entry in catalogue:
		_environment_selector.add_item(str(entry.get("title", entry.get("id", "Environment"))))
	ready_ok = load_environment_index(0)
	exhibition_ready.emit()
	_handle_command_line.call_deferred()

func _build_world() -> void:
	world_environment = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(.003,.006,.009)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(.55,.65,.70)
	env.ambient_light_energy = _ambient
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = .35
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	world_environment.environment = env
	_inspection_environment.bind(env)
	add_child(world_environment)
	compositor = LayeredRenderer.new()
	add_child(compositor)
	streamer = EnvironmentStreamer.new()
	streamer.renderer = compositor
	streamer.environment_ready.connect(_stream_ready)
	streamer.environment_failed.connect(_stream_failed)
	add_child(streamer)
	spatial_fx = SpatialFX.new()
	add_child(spatial_fx)
	survey_tug = SurveyTug.new()
	survey_tug.name = "ExteriorSurveyTug"
	survey_tug.automatic_presentation = false
	add_child(survey_tug)
	camera = Camera3D.new()
	camera.current = true
	add_child(camera)
	_light_root = Node3D.new()
	_light_root.name = "AuthoredLights"
	add_child(_light_root)
	_survey_light = OmniLight3D.new()
	_survey_light.name = "SalvagerSurveyLamp"
	_survey_light.light_color = Color(1.0,.77,.48)
	_survey_light.light_energy = 3.0
	_survey_light.omni_range = 9.0
	_survey_light.omni_attenuation = 1.25
	_survey_light.shadow_enabled = true
	_survey_light.position = Vector3(-5,1,4)
	add_child(_survey_light)
	actor = PreviewActor.new()
	actor.name = "SnapshotDrivenSalvager"
	add_child(actor)
	telemetry = Telemetry.new()
	add_child(telemetry)

func load_environment_index(index: int) -> bool:
	if catalogue.is_empty() or index < 0 or index >= catalogue.size():
		return false
	var entry: Dictionary = catalogue[index]
	var path := str(entry.get("manifest", ""))
	if not _load_manifest(path):
		return false
	selected_index = index
	_environment_selector.select(index)
	_place_number.text = "%02d  /  %02d" % [index+1,catalogue.size()]
	return true

func _load_manifest(path: String) -> bool:
	var checked: Dictionary = ManifestPreflight.inspect(path)
	if not checked.ok:
		_status.text = "Environment rejected: " + str(checked.errors)
		return false
	var receipt: Dictionary = compositor.load_manifest(checked.manifest)
	if not receipt.get("ok", false):
		_fail("Environment rejected: " + str(receipt.get("errors", [])))
		return false
	return _finish_loaded_manifest()

func _finish_loaded_manifest() -> bool:
	current_manifest = compositor.get_manifest()
	var fx_receipt: Dictionary = spatial_fx.set_environment(current_manifest)
	var fx_status: String = "" if fx_receipt.get("accepted", false) else "Effects intake: " + str(fx_receipt.get("reason", "unknown rejection"))
	_rebuild_lights()
	compositor.configure_camera(camera, get_viewport().get_visible_rect().size.aspect())
	compositor.set_camera_zoom(_zoom)
	camera_pan = Vector2.ZERO
	compositor.set_camera_pan(camera_pan)
	mock.enter_environment(current_manifest)
	mock.enabled = true
	actor.reset_entity(mock.entity_id)
	actor.apply_snapshot(mock.snapshot())
	var tug_receipt: Dictionary = _configure_survey_tug()
	if not tug_receipt.get("accepted",false):
		fx_status += ("\n" if not fx_status.is_empty() else "") + "Survey tug: " + str(tug_receipt.get("reason","rejected"))
	_place_label.text = str(current_manifest.get("title", current_manifest.environment_id))
	_description.text = str(current_manifest.get("description", ""))
	_status.text = fx_status
	_rebuild_layer_controls()
	_telemetry_context = {"environment_id":current_manifest.environment_id,"quality":quality,
		"projection":current_manifest.projection,"motion_source":"visual_mock",
		"surface_view":_inspection_view,"inspection_active":_inspection_view != "lit",
		"survey_tug_source_mode":_survey_tug_source_mode,"survey_tug_simulation_authority":false,
		"source_revision":_source_revision(),"target":"Windows11 / Ryzen5600X / TITAN RTX / 1080p Vulkan",
		"target_is_measurement":false}
	set_quality(quality)
	telemetry.set_context(_telemetry_context)
	if not _capture_started:
		telemetry.start_capture(120, 7200)
		_capture_started = true
	ready_ok = true
	environment_changed.emit(str(current_manifest.environment_id))
	return true

func _stream_ready(ticket: int, _environment_id: String, _result: Dictionary) -> void:
	_request_results[ticket] = _finish_loaded_manifest()

func _stream_failed(ticket: int, errors: Array) -> void:
	_status.text = "Environment rejected: " + str(errors)
	_request_results[ticket] = false

func _request_manifest(path: String) -> bool:
	var checked: Dictionary = ManifestPreflight.inspect(path)
	if not checked.ok:
		_status.text = "Environment rejected: " + str(checked.errors)
		return false
	_request_results.clear()
	var ticket: int = streamer.request_environment(checked.manifest)
	var started: int = Time.get_ticks_msec()
	while not _request_results.has(ticket):
		await get_tree().process_frame
		if Time.get_ticks_msec() - started > 120000:
			streamer.cancel_pending()
			_status.text = "Environment preparation timed out; the current scene is retained."
			return false
	var accepted: bool = bool(_request_results[ticket])
	_request_results.erase(ticket)
	return accepted

func _preview_manifest(path: String) -> void:
	if _transition_busy:
		return
	_transition_busy = true
	await _request_manifest(path)
	_transition_busy = false

func _rebuild_lights() -> void:
	for old in _light_root.get_children():
		_light_root.remove_child(old)
		old.queue_free()
	_lights.clear()
	for descriptor in current_manifest.get("lights", []):
		var light := OmniLight3D.new()
		light.name = str(descriptor.get("id", "WorkLight"))
		var p: Array = descriptor.get("position_m", [0,3,4])
		light.position = Vector3(float(p[0]),float(p[1]),float(p[2]))
		var c: Array = descriptor.get("color", [1,.65,.35])
		light.light_color = Color(float(c[0]),float(c[1]),float(c[2]))
		light.light_energy = float(descriptor.get("energy",1.2))
		light.omni_range = float(descriptor.get("range_m",12))
		light.shadow_enabled = quality == "full"
		_light_root.add_child(light)
		_lights.append(light)

func set_quality(value: String) -> bool:
	if not value in QUALITY_NAMES:
		return false
	quality = value
	compositor.set_quality(value)
	spatial_fx.set_quality(value)
	survey_tug.set_quality(value)
	_inspection_environment.set_requested("glow_enabled", true)
	_inspection_environment.set_requested("volumetric_fog_enabled", bool(spatial_fx.get_quality_profile().get("volumetric",false)))
	_apply_inspection_visibility()
	_survey_light.shadow_enabled = value != "performance"
	for light in _lights:
		light.shadow_enabled = value == "full"
	get_viewport().msaa_3d = Viewport.MSAA_2X if value == "full" else Viewport.MSAA_DISABLED
	_quality_selector.select(QUALITY_NAMES.find(value))
	if is_instance_valid(telemetry):
		_telemetry_context.merge({"quality":quality,"environment_id":current_manifest.get("environment_id","")},true)
		telemetry.set_context(_telemetry_context)
	return true

func set_debug_view(value: String) -> bool:
	if not value in DEBUG_NAMES or not compositor.set_debug_view(value):
		return false
	var was_inspecting: bool = _inspection_view != "lit"
	var inspecting: bool = value != "lit"
	if inspecting and not was_inspecting:
		_inspection_actor_visible = actor.visible
	_inspection_view = value
	_inspection_environment.set_active(inspecting)
	if was_inspecting and not inspecting:
		actor.visible = _inspection_actor_visible
	_apply_inspection_visibility()
	if is_instance_valid(_debug_selector):
		_debug_selector.select(DEBUG_NAMES.find(value))
	_update_inspection_note()
	if is_instance_valid(telemetry):
		_telemetry_context.merge({"surface_view":value,"inspection_active":inspecting},true)
		telemetry.set_context(_telemetry_context)
	return true

func set_exposure(value: float) -> bool:
	if not is_finite(value) or value <= 0.0:
		return false
	return _inspection_environment.set_requested("tonemap_exposure", value)

func get_inspection_state() -> Dictionary:
	var state: Dictionary = _inspection_environment.get_state()
	state.merge({"view": _inspection_view, "effects_requested": _effects_enabled,
		"effects_effective": spatial_fx.fx_enabled, "actor_visible": actor.visible}, true)
	return state

func _apply_inspection_visibility() -> void:
	# Suppress FogVolumes, local lights, particles and screen-refraction meshes
	# through the FX component's visibility policy, preserving every kind toggle.
	spatial_fx.set_enabled(_effects_enabled and _inspection_view == "lit")
	# Requested effects and effective inspection visibility are independent.
	survey_tug.set_effects_enabled(_effects_enabled)
	survey_tug.set_render_enabled(_inspection_view == "lit")
	if _inspection_view != "lit":
		actor.visible = false

func _update_inspection_note() -> void:
	if not is_instance_valid(_inspection_note):
		return
	if _inspection_view == "lit":
		_inspection_note.text = "Lit uses the presentation exposure, atmosphere and effects."
	elif _inspection_view == "albedo":
		_inspection_note.text = "Source colour · neutral display. Actor and effects are hidden. Exposure edits apply when Lit returns."
	elif _inspection_view == "emissive":
		_inspection_note.text = "Emission response · neutral display, with the current emissive multiplier. Values above display white clip. Actor and effects are hidden."
	else:
		_inspection_note.text = "Composited map data · linear display at exposure 1. Glow, fog, colour adjustment, actor and effects are hidden. Exposure edits apply when Lit returns."

func set_effects_enabled(value: bool) -> void:
	_effects_enabled = value
	_apply_inspection_visibility()

func _exit_tree() -> void:
	if is_instance_valid(survey_tug):
		survey_tug.retire_environment()
	_inspection_environment.set_active(false)

func set_presentation_visible(value: bool) -> void:
	_chrome.visible = value
	_lab.visible = false

func set_survey_light(position_m: Vector3, energy: float) -> void:
	_pointer_light = false
	_survey_light.position = position_m
	_survey_light.light_energy = energy
	_survey_light.visible = true

func apply_actor_snapshot(snapshot: Dictionary, completed_tick: Variant = null, completed_sequence: Variant = null) -> bool:
	# A first external handoff is explicit and validated before releasing the fixture
	# binding. Subsequent updates retain entity, generation and transport fences.
	if mock.enabled:
		var probe := SnapshotInterpolator.new()
		if not probe.submit_snapshot(snapshot, completed_tick, completed_sequence).ok:
			return false
		actor.reset_entity(str(snapshot.entity_id))
	if actor.apply_snapshot(snapshot, completed_tick, completed_sequence):
		mock.enabled = false
		_telemetry_context["motion_source"] = "external_completed_snapshot"
		telemetry.set_context(_telemetry_context)
		return true
	return false

func _survey_tug_art_frame() -> Transform3D:
	# The renderer owns the authored camera basis. Completed external hull poses
	# are already sector metres and must never receive this transform a second time.
	var origin: Vector3 = compositor.art_to_sector(Vector3.ZERO)
	var art_basis := Basis(compositor.art_to_sector(Vector3.RIGHT)-origin,
		compositor.art_to_sector(Vector3.UP)-origin,
		compositor.art_to_sector(Vector3.BACK)-origin)
	return Transform3D(art_basis,origin)

func _configure_survey_tug() -> Dictionary:
	if current_manifest.get("environment_id","") != SURVEY_TUG_ENVIRONMENT:
		survey_tug.retire_environment()
		_survey_tug_source_mode = "retired"
		return {"accepted":true,"source_mode":"retired","simulation_authority":false}
	survey_tug.set_quality(quality)
	survey_tug.set_effects_enabled(_effects_enabled)
	survey_tug.set_render_enabled(_inspection_view == "lit")
	var receipt: Dictionary = survey_tug.configure_environment(current_manifest,_survey_tug_art_frame(),true)
	if not receipt.get("accepted",false):
		survey_tug.retire_environment()
	_survey_tug_source_mode = str(receipt.get("source_mode","retired"))
	return receipt

func configure_survey_tug_source(sector_id: String, expected_entity: String,
		thruster_ids: Dictionary = {}) -> Dictionary:
	# A coordinator binds the real sector and actuator IDs explicitly. An incoming
	# packet never chooses a coordinate frame, sector or presentation source.
	if current_manifest.get("environment_id","") != SURVEY_TUG_ENVIRONMENT:
		return {"accepted":false,"reason":"Survey tug is only available in the selected exterior.","simulation_authority":false}
	if sector_id.is_empty() or expected_entity.is_empty():
		return {"accepted":false,"reason":"Explicit external sector and vessel identities are required.","simulation_authority":false}
	var configured: Dictionary = current_manifest.duplicate(true)
	configured["sector_id"] = sector_id
	var receipt: Dictionary = survey_tug.configure_environment(configured,
		_survey_tug_art_frame(),true,expected_entity,thruster_ids)
	if receipt.get("accepted",false):
		_set_survey_tug_source_mode(str(receipt.get("source_mode","visual_fixture")))
		_apply_inspection_visibility()
	return receipt

func submit_survey_tug_snapshot(record: Dictionary, completed_tick: int, sequence: int) -> Dictionary:
	# The controller validates the hull-basis snapshot, exhaust and replay fences
	# atomically before relinquishing the labelled visual fixture.
	var receipt: Dictionary = survey_tug.submit_completed_snapshot(record,completed_tick,sequence)
	if receipt.get("accepted",false):
		_set_survey_tug_source_mode("completed_snapshot_input")
	return receipt

func _set_survey_tug_source_mode(value: String) -> void:
	if _survey_tug_source_mode == value:
		return
	_survey_tug_source_mode = value
	if is_instance_valid(telemetry):
		_telemetry_context.merge({"survey_tug_source_mode":value,
			"survey_tug_simulation_authority":false},true)
		telemetry.set_context(_telemetry_context)

func get_survey_tug_statistics() -> Dictionary:
	# A sparse query for the lab/benchmark, never part of the per-frame path.
	if is_instance_valid(survey_tug):
		return survey_tug.get_statistics()
	return {"active":false,"source_mode":"retired","model":{},"pose":{},"exhaust":{},
		"simulation_authority":false,"physics_bodies":0,"extrapolation":false}

func apply_environment_event(event: Dictionary) -> Dictionary:
	return spatial_fx.apply_event(event)

func _process(delta: float) -> void:
	if not ready_ok:
		return
	_clock += delta
	# Benchmarks disable only the actor mock. The tug still has exactly one
	# manual presentation update, and the user pause stops its fixture clock.
	if not paused:
		survey_tug.advance_presentation(delta)
	if paused and mock.enabled:
		actor.apply_motion_hint([0,0,0])
	if not paused and mock.enabled:
		var movement := Vector3.ZERO
		var focus: Control = get_viewport().gui_get_focus_owner()
		if not (focus is LineEdit or focus is TextEdit) and not _file_dialog.visible:
			movement.x = float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
			movement.y = float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
			movement.z = float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
		var snapshot: Dictionary = mock.advance(delta, movement)
		actor.apply_snapshot(snapshot)
		var target_pan := Vector2(actor.position.x*.10, (actor.position.y+5.5)*.07)
		camera_pan = camera_pan.lerp(target_pan, 1.0-exp(-3.0*delta))
		compositor.set_camera_pan(camera_pan)
	if _pointer_light and _survey_enabled:
		var pointer := get_viewport().get_mouse_position()
		var ray_origin := camera.project_ray_origin(pointer)
		var ray_direction := camera.project_ray_normal(pointer)
		var plane_origin: Vector3 = compositor.art_to_sector(Vector3(0,0,4))
		var plane_normal: Vector3 = compositor.art_to_sector(Vector3(0,0,5)) - plane_origin
		var plane := Plane(plane_normal.normalized(), plane_origin)
		var intersection: Variant = plane.intersects_ray(ray_origin, ray_direction)
		if intersection is Vector3:
			var art_point: Vector3 = compositor.sector_to_art(intersection)
			art_point.x = clampf(art_point.x,-16,16)
			art_point.y = clampf(art_point.y,-8,8)
			var target: Vector3 = compositor.art_to_sector(art_point)
			_survey_light.position = _survey_light.position.lerp(target, 1.0-exp(-8.0*delta))
	_ui_clock += delta
	if _ui_clock >= .5:
		_ui_clock = 0.0
		if _lab.visible:
			_refresh_statistics()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F1, KEY_TAB:
			_lab.visible = not _lab.visible
		KEY_ESCAPE:
			_lab.visible = false
		KEY_E:
			transition(1)
		KEY_Q:
			transition(-1)
		KEY_C:
			set_presentation_visible(not _chrome.visible)
		KEY_SPACE:
			paused = not paused
		KEY_L:
			_survey_enabled = not _survey_enabled
			_survey_light.visible = _survey_enabled

func transition(direction: int) -> void:
	if _transition_busy or catalogue.is_empty():
		return
	_transition_to_index(posmod(selected_index+direction,catalogue.size()))

func _transition_to_index(index: int) -> void:
	if _transition_busy or index < 0 or index >= catalogue.size():
		return
	_transition_busy = true
	_fade.visible = true
	var tween := create_tween()
	tween.tween_property(_fade,"color:a",1.0,.18)
	await tween.finished
	var accepted: bool = await _request_manifest(str(catalogue[index].manifest))
	if accepted:
		selected_index = index
		_environment_selector.select(index)
		_place_number.text = "%02d  /  %02d" % [index+1,catalogue.size()]
	await get_tree().process_frame
	tween = create_tween()
	tween.tween_property(_fade,"color:a",0.0,.35)
	await tween.finished
	_fade.visible = false
	_transition_busy = false

func _build_interface() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	_chrome = Control.new()
	_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_chrome)
	var masthead := VBoxContainer.new()
	masthead.position = Vector2(34,27)
	masthead.add_theme_constant_override("separation",3)
	_chrome.add_child(masthead)
	masthead.add_child(_label("ENTROPY   /   STATION",28,CREAM))
	masthead.add_child(_label("THE SEPULCHRAL ANCHORAGE",12,AMBER))
	masthead.add_child(_label("Environmental exhibition  ·  Experimental",12,MUTED))
	var bottom := VBoxContainer.new()
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 34
	bottom.offset_right = 950
	bottom.offset_top = -150
	bottom.offset_bottom = -24
	bottom.add_theme_constant_override("separation",6)
	_chrome.add_child(bottom)
	_place_number = _label("01 / 05",12,TEAL)
	bottom.add_child(_place_number)
	_place_label = _label("Opening the archive…",32,CREAM)
	bottom.add_child(_place_label)
	_description = _label("",14,MUTED)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.x = 700
	bottom.add_child(_description)
	bottom.add_child(_label("A D  Move    W S  Float    Z X  Depth    Mouse  Survey lamp    Q E  Passages    F1  Visual lab",12,TEAL))
	var top_right := HBoxContainer.new()
	top_right.anchor_left = 1
	top_right.anchor_right = 1
	top_right.offset_left = -350
	top_right.offset_right = -28
	top_right.offset_top = 28
	top_right.add_theme_constant_override("separation",8)
	_chrome.add_child(top_right)
	_quality_selector = OptionButton.new()
	for quality_name in QUALITY_NAMES:
		_quality_selector.add_item(quality_name.capitalize())
	_quality_selector.select(1)
	_quality_selector.item_selected.connect(func(index: int): set_quality(QUALITY_NAMES[index]))
	_style_button(_quality_selector)
	top_right.add_child(_quality_selector)
	top_right.add_child(_button("Visual lab  F1",func(): _lab.visible = not _lab.visible))
	var passage := HBoxContainer.new()
	passage.anchor_left = 1
	passage.anchor_right = 1
	passage.anchor_top = 1
	passage.anchor_bottom = 1
	passage.offset_left = -330
	passage.offset_right = -28
	passage.offset_top = -67
	passage.offset_bottom = -28
	passage.add_theme_constant_override("separation",8)
	_chrome.add_child(passage)
	passage.add_child(_button("‹  Previous",func(): transition(-1)))
	passage.add_child(_button("Next passage  ›",func(): transition(1)))
	_status = _label("",14,Color("#e2a878"))
	_status.position = Vector2(34,125)
	_status.custom_minimum_size = Vector2(1000,60)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chrome.add_child(_status)
	_build_lab()
	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(.003,.006,.009,0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	_ui.add_child(_fade)
	_file_dialog = FileDialog.new()
	_file_dialog.title = "Preview an authored environment"
	_file_dialog.access = FileDialog.ACCESS_RESOURCES
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.filters = PackedStringArray(["*.json ; Environment manifest"])
	_file_dialog.file_selected.connect(_preview_manifest)
	_ui.add_child(_file_dialog)

func _build_lab() -> void:
	_lab = PanelContainer.new()
	_lab.anchor_left = 1
	_lab.anchor_right = 1
	_lab.anchor_bottom = 1
	_lab.offset_left = -430
	_lab.offset_right = -28
	_lab.offset_top = 90
	_lab.offset_bottom = -90
	_lab.add_theme_stylebox_override("panel",_panel(Color(.027,.045,.049,.97)))
	_lab.visible = false
	_ui.add_child(_lab)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lab.add_child(scroll)
	_lab_content = VBoxContainer.new()
	_lab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lab_content.add_theme_constant_override("separation",10)
	scroll.add_child(_lab_content)
	_lab_content.add_child(_label("VISUAL LABORATORY",18,CREAM))
	var note := _label("Motion and machinery cues here are visual fixtures. Physics and habitat authority remain with their sibling systems.",12,MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 350
	_lab_content.add_child(note)
	_environment_selector = OptionButton.new()
	_style_button(_environment_selector)
	_environment_selector.item_selected.connect(_transition_to_index)
	_lab_content.add_child(_environment_selector)
	_lab_content.add_child(_button("Open project environment manifest…",func(): _file_dialog.popup_centered_ratio(.7)))
	_lab_content.add_child(_label("SURFACE / CAMERA",13,AMBER))
	_debug_selector = OptionButton.new()
	for label in DEBUG_LABELS:
		_debug_selector.add_item(label)
	_debug_selector.item_selected.connect(func(index: int): set_debug_view(DEBUG_NAMES[index]))
	_style_button(_debug_selector)
	_lab_content.add_child(_debug_selector)
	_inspection_note = _label("",12,MUTED)
	_inspection_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspection_note.custom_minimum_size.x = 350
	_lab_content.add_child(_inspection_note)
	_update_inspection_note()
	_slider("Normal response",0,2,1,.05,func(value: float): compositor.set_normal_strength(value))
	_slider("Emissive response",0,4,1,.05,func(value: float): compositor.set_emission_strength(value))
	_slider("Presentation exposure",.35,2,1,.05,func(value: float): set_exposure(value))
	_slider("Ambient fill",0,1.5,_ambient,.05,func(value: float): world_environment.environment.ambient_light_energy = value)
	_slider("Camera zoom",.8,1.8,_zoom,.01,func(value: float): _zoom=value; compositor.set_camera_zoom(value))
	_check("Calibrated depth reconstruction (experimental)",false,func(value: bool): compositor.set_depth_enabled(value))
	_check("Mouse survey light",true,func(value: bool): _pointer_light=value; _survey_light.visible=value)
	_check("Pause visual motion",false,func(value: bool): paused=value)
	_lab_content.add_child(_label("LAYER STACK",13,AMBER))
	_layer_controls = VBoxContainer.new()
	_layer_controls.add_theme_constant_override("separation",4)
	_lab_content.add_child(_layer_controls)
	_lab_content.add_child(_button("Restore every layer",func(): compositor.solo_layer(""); _rebuild_layer_controls()))
	_lab_content.add_child(_label("SPATIAL EFFECTS",13,AMBER))
	_check("Enable spatial effects",true,func(value: bool): set_effects_enabled(value))
	for kind in FX_KINDS:
		_check(kind.capitalize(),true,func(value: bool): spatial_fx.set_kind_enabled(kind,value))
	_lab_content.add_child(_button("Machinery pulse (fixture event)",_mock_machinery_event))
	_lab_content.add_child(_label("MEASUREMENTS",13,AMBER))
	_stats_label = _label("",12,MUTED)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.custom_minimum_size.x = 350
	_lab_content.add_child(_stats_label)
	_lab_content.add_child(_button("Export current capture",_export_capture))
	_lab_content.add_child(_label("Z / X move the actor through depth.\nSpace pauses motion; C hides the interface.\nTexture figures are logical estimates, not driver VRAM.",12,MUTED))

func _rebuild_layer_controls() -> void:
	for child in _layer_controls.get_children():
		_layer_controls.remove_child(child)
		child.queue_free()
	for record in compositor.get_layer_records():
		var row := HBoxContainer.new()
		var check := CheckBox.new()
		check.text = "%s  ·  %.1f m" % [str(record.id).capitalize(),float(record.depth_m)]
		check.button_pressed = record.visible
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.add_theme_color_override("font_color",CREAM)
		check.toggled.connect(func(value: bool): compositor.set_layer_visible(str(record.id),value))
		row.add_child(check)
		row.add_child(_button("Solo",func(): compositor.solo_layer(str(record.id)); _rebuild_layer_controls()))
		_layer_controls.add_child(row)

func _refresh_statistics() -> void:
	var c: Dictionary = compositor.get_statistics()
	var f: Dictionary = spatial_fx.get_statistics()
	var t: Dictionary = telemetry.get_summary()
	var tug: Dictionary = get_survey_tug_statistics()
	_stats_label.text = "Renderer: %s\nResolution: %s\nLayers: %d  /  textures: %d\nTexture estimate: %.1f MiB (+mips)\nPer-layer full-screen viewports: %d\n\nFrame capture:\n%s\n\nSpatial effects:\n%s\n\nSurvey tug (presentation only):\n%s" % [
		RenderingServer.get_current_rendering_method(),str(get_viewport().get_visible_rect().size),
		int(c.get("visible_layers",0)),int(c.get("unique_textures",0)),
		float(c.get("estimated_rgba8_with_mips_bytes",0))/1048576.0,
		int(c.get("full_resolution_layer_viewports",0)),
		JSON.stringify(t,"  "),JSON.stringify(f,"  "),JSON.stringify(tug,"  ")]

func _mock_machinery_event() -> void:
	var regions: Array = current_manifest.get("fx_regions", [])
	if regions.is_empty():
		return
	var region: Dictionary = regions.back()
	var event: Dictionary = mock.event("fx.trigger",{"kind":region.kind,"region_id":region.id,"intensity":1.0,"position_m":region.position_m},str(region.get("source_entity_id","visual_mock:machine")))
	var receipt: Dictionary = spatial_fx.apply_event(event)
	_status.text = "Visual fixture event: " + str(receipt)

func _export_capture() -> void:
	var stamp := str(Time.get_unix_time_from_system()).replace(".","_")
	var path := "user://visual-capture-" + stamp + ".json"
	var receipt: Dictionary = telemetry.write_capture(path)
	_status.text = "Capture: " + ProjectSettings.globalize_path(path) if receipt.get("ok",false) else str(receipt)

func _slider(caption: String, minimum: float, maximum: float, initial: float, step_size: float, callback: Callable) -> void:
	var row := HBoxContainer.new()
	var title := _label(caption,12,MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var value_label := _label("%.2f" % initial,12,TEAL)
	row.add_child(value_label)
	_lab_content.add_child(row)
	var slider := HSlider.new()
	slider.min_value=minimum
	slider.max_value=maximum
	slider.step=step_size
	slider.value=initial
	slider.value_changed.connect(func(value: float): value_label.text="%.2f" % value; callback.call(value))
	_lab_content.add_child(slider)

func _check(caption: String, initial: bool, callback: Callable) -> void:
	var result := CheckBox.new()
	result.text=caption
	result.button_pressed=initial
	result.add_theme_color_override("font_color",CREAM)
	result.toggled.connect(callback)
	_lab_content.add_child(result)

static func _label(value: String, size: int, colour: Color) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_color_override("font_color",colour)
	result.add_theme_font_size_override("font_size",size)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func _panel(colour: Color) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color=colour
	result.border_color=Color(.26,.34,.33,.8)
	result.set_border_width_all(1)
	result.set_content_margin_all(13)
	result.set_corner_radius_all(3)
	return result

static func _style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal",_panel(Color(.025,.04,.045,.9)))
	button.add_theme_stylebox_override("hover",_panel(Color(.09,.14,.14,.95)))
	button.add_theme_stylebox_override("pressed",_panel(Color(.13,.2,.19,.95)))
	button.add_theme_color_override("font_color",CREAM)
	button.add_theme_font_size_override("font_size",13)

static func _button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text=caption
	_style_button(button)
	button.pressed.connect(callback)
	return button

func _fail(message: String) -> void:
	_status.text = message
	push_error(message)

func _source_revision() -> String:
	var path := "res://presentation/exhibition/BUILD_IDENTITY.json"
	if FileAccess.file_exists(path):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if value is Dictionary:
			return str(value.get("source_commit","unrecorded"))
	return "source checkout: see git HEAD"

func _handle_command_line() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-manifest="):
			_load_manifest(arg.trim_prefix("--visual-manifest="))
		elif arg.begins_with("--visual-environment="):
			load_environment_index(int(arg.trim_prefix("--visual-environment=")))
		elif arg == "--visual-lab":
			_lab.visible = true
		elif arg.begins_with("--visual-quality="):
			set_quality(arg.trim_prefix("--visual-quality="))


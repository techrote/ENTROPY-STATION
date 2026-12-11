extends Node3D
## ES-EXPEDITION-004. Read-only layered world fed by completed physical/habitat state.
## The original exhibition remains independent. This scene never creates a mock
## actor, chooses a room for gameplay, advances a machine, or moves a physical body.

signal environment_changed(environment_id: String)
signal presentation_rejected(reason: String)

const Registration = preload("res://presentation/expedition/registration.gd")
const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const HybridActor = preload("res://presentation/layered/hybrid_actor_presenter.gd")
const ActorModel = preload("res://presentation/expedition/expedition_actor.gd")
const ShipView = preload("res://presentation/expedition/expedition_ship.gd")
const SpatialFX = preload("res://presentation/fx/spatial_fx.gd")
const SiblingAdapter = preload("res://presentation/fx/sibling_event_adapter.gd")
const InspectionEnvironment = preload("res://presentation/layered/inspection_environment.gd")
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
const PoseValidator = preload("res://presentation/layered/snapshot_interpolator.gd")
const RegisteredProps = preload("res://presentation/expedition/registered_props.gd")
const OccludedSilhouette = preload("res://presentation/expedition/occluded_silhouette.gdshader")
const DEBUG_VIEWS := ["lit", "albedo", "normal", "emissive", "depth", "alpha", "roughness", "ao", "material"]

var compositor: Node3D
var camera: Camera3D
var actor: Node3D
var ship: Node3D
var spatial_fx: Node3D
var telemetry: Node
var world_environment: WorldEnvironment
var current_manifest: Dictionary = {}
var quality: String = "balanced"
var ready_ok: bool = false
var last_error: String = ""
var _registration: Dictionary = {}
var _physical_frame := Transform3D.IDENTITY
var _actor_model: Node3D
var _survey_light: OmniLight3D
var _light_root: Node3D
var _geometry_root: Node3D
var _interaction_root: Node3D
var _cargo_root: Node3D
var _debug_root: Node3D
var _tether: MeshInstance3D
var _tether_mesh: ImmediateMesh
var _inspection = InspectionEnvironment.new()
var _inspection_view: String = "lit"
var _effects_enabled: bool = true
var _survey_enabled: bool = true
var _geometry_debug: bool = false
var _lights: Array[OmniLight3D] = []
var _light_base_energy: Array[float] = []
var _camera_pan := Vector2.ZERO
var _camera_target := Vector2.ZERO
var _completed_actor: Dictionary = {}
var _last_physical: Dictionary = {}
var _last_habitat: Dictionary = {}
var _last_tick: int = -1
var _last_sequence: int = -1
var _last_habitat_tick: int = -1
var _session: int = 0
var _accepted: int = 0
var _rejected: int = 0
var _transitions: int = 0
var _transition_ms: float = 0.0
var _habitat_power: float = 0.0
var _pressure_pa: float = 0.0
var _smoke_fraction: float = 0.0
var _geometry_records: Array = []
var _interaction_nodes: Dictionary = {}
var _cargo_nodes: Dictionary = {}
var _hatch_nodes: Dictionary = {}
var _last_interaction_signature: String = ""
var _tether_state: Dictionary = {}
var _environment_history: Array[String] = []
var _current_manifest_path: String = ""
var _pressure_fences: Dictionary = {}
var _pose_validator = PoseValidator.new()
var _cargo_claimed: Dictionary = {}
var _equipment_nodes: Dictionary = {}
var _suit_lamp_fraction: float = 1.0
var _registered_breach: String = ""
var _occlusion_assist: bool = true
var _occlusion_material: ShaderMaterial

func _ready() -> void:
	name = "CompletedExpeditionPresentation"
	world_environment = WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#020509")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8ea8b2")
	environment.ambient_light_energy = 0.36
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.05
	environment.glow_enabled = true
	environment.glow_intensity = 0.27
	environment.volumetric_fog_enabled = false
	environment.volumetric_fog_density = 0.0
	world_environment.environment = environment
	add_child(world_environment)
	_inspection.bind(environment)
	compositor = LayeredRenderer.new()
	add_child(compositor)
	camera = Camera3D.new()
	camera.current = true
	add_child(camera)
	spatial_fx = SpatialFX.new()
	add_child(spatial_fx)
	actor = HybridActor.new()
	actor.name = "CompletedPhysicalExplorer"
	add_child(actor)
	_actor_model = ActorModel.new()
	actor.adopt_live_model(_actor_model)
	_occlusion_material = ShaderMaterial.new()
	_occlusion_material.shader = OccludedSilhouette
	_occlusion_material.set_shader_parameter("assistance_enabled", _occlusion_assist)
	_attach_occlusion_material(_actor_model)
	actor.visible = false
	ship = ShipView.new()
	ship.name = "CompletedPhysicalVessel"
	add_child(ship)
	ship.visible = false
	_light_root = _root("InfrastructureLights")
	_geometry_root = _root("RegisteredWalkingSurfaces")
	_interaction_root = _root("PhysicalInteractionAnchors")
	_cargo_root = _root("PhysicalSalvage")
	_debug_root = _root("ColliderRegistrationDiagnostics")
	_survey_light = OmniLight3D.new()
	_survey_light.name = "PhysicalSuitLamp"
	_survey_light.light_color = Color("#ffe2a7")
	_survey_light.light_energy = 3.4
	_survey_light.omni_range = 7.0
	_survey_light.omni_attenuation = 1.3
	_survey_light.shadow_enabled = true
	add_child(_survey_light)
	_tether = MeshInstance3D.new()
	_tether_mesh = ImmediateMesh.new()
	_tether.mesh = _tether_mesh
	_tether.material_override = _material(Color("#d5c78a"), 0.25, true)
	add_child(_tether)
	telemetry = Telemetry.new()
	add_child(telemetry)
	telemetry.start_capture(120, 18000)
	set_quality(quality)
	get_viewport().size_changed.connect(_resize)

func _root(label: String) -> Node3D:
	var node := Node3D.new()
	node.name = label
	add_child(node)
	return node

func submit_state(physical: Dictionary, habitat: Dictionary) -> Dictionary:
	if not is_inside_tree() or not is_instance_valid(compositor):
		return _reject("Presentation is not attached to the application")
	var tick: int = int(physical.get("tick", physical.get("completed_tick", -1)))
	var sequence: int = int(physical.get("sequence", tick))
	if tick < 0 or sequence < 0:
		return _reject("Completed physical tick and sequence are required")
	if tick < _last_tick or sequence < _last_sequence:
		return _reject("Stale cumulative snapshot; reset_session is required after a committed load")
	if (tick > _last_tick and sequence == _last_sequence) or (sequence > _last_sequence and tick == _last_tick):
		return _reject("Completed physical tick and sequence must advance together")
	var actor_record: Dictionary = physical.get("actor_record", physical.get("actor", {}))
	var actor_checked: Dictionary = _validate_pose(actor_record, tick, sequence)
	if not actor_checked.ok or actor_record.get("physics_domain", "none") == "none":
		return _reject("Physical explorer record rejected: " + str(actor_checked.get("reason", "An active physical domain is required")))
	var exterior: bool = actor_record.get("physics_domain", "") == "3d"
	var canonical_ship: Dictionary = {}
	if exterior:
		var ship_checked: Dictionary = _canonical_ship(physical.get("ship", {}), tick, sequence)
		if not ship_checked.ok:
			return _reject("Physical vessel record rejected: " + str(ship_checked.reason))
		canonical_ship = ship_checked.record
	var registration: Dictionary = Registration.resolve(physical, habitat)
	if not registration.get("ok", false):
		return _reject(str(registration.get("reason", "Registration rejected")))
	var changed: bool = str(registration.key) != str(_registration.get("key", ""))
	if changed and not _bind_environment(registration, physical, habitat):
		return _reject(last_error)
	_last_physical = physical
	_last_habitat = habitat
	var accepted_pose: bool = false
	if changed or (tick > _last_tick and sequence > _last_sequence):
		if not actor_record.is_empty() and actor_record.get("physics_domain", "none") != "none":
			var mapped: Dictionary = Registration.map_record(actor_record, _physical_frame)
			var receipt: Dictionary = actor.submit_snapshot(mapped, tick, sequence, changed)
			if receipt.get("ok", false):
				_completed_actor = mapped
				_actor_model.apply_physical_motion(mapped)
				accepted_pose = true
			else:
				return _reject("Physical explorer pose rejected: " + str(receipt.get("reason", "Actor pose rejected")))
		var ship_record: Dictionary = canonical_ship
		if bool(_registration.exterior) and not ship_record.is_empty():
			var mapped_ship: Dictionary = Registration.map_record(ship_record, _physical_frame)
			var ship_receipt: Dictionary = ship.submit_physical_snapshot(mapped_ship, tick, sequence, changed)
			if not ship_receipt.get("ok", false):
				return _reject("Physical vessel pose rejected: " + str(ship_receipt.get("reason", "Ship pose rejected")))
		_sync_cargo(physical.get("cargo", []), tick, sequence, changed)
		_sync_equipment(physical.get("placements", {}), tick, sequence, changed)
		_tether_state = physical.get("tether", {})
		_last_tick = tick
		_last_sequence = sequence
		_accepted += 1
	_refresh_habitat(habitat, changed)
	_sync_interactions(habitat.get("interaction_points", habitat.get("interactions", [])))
	_sync_hatches(physical.get("hatches", []))
	if changed:
		# A new room frame may begin halfway up a physical shaft. Frame its
		# completed position immediately; easing from the room's ground baseline
		# briefly hides a valid explorer at a vertical compartment boundary.
		var follow_ship: bool = exterior and str(physical.get("control_mode", "")) == "ship"
		var focus: Vector3 = _physical_frame * Registration.position_of(canonical_ship) if follow_ship else Registration.position_of(_completed_actor)
		_camera_pan = _camera_target_for(focus, exterior)
		_camera_target = _camera_pan
		compositor.set_camera_pan(_camera_pan)
	_refresh_visibility()
	ready_ok = true
	last_error = ""
	return {"ok": true, "tick": tick, "sequence": sequence, "actor_pose_accepted": accepted_pose,
		"registration": _registration.key, "environment_id": current_manifest.get("environment_id", ""),
		"source": "completed_physical_and_habitat_state", "simulation_authority": false}

func _validate_pose(record: Dictionary, tick: int, sequence: int) -> Dictionary:
	# Validate the producer's exact record before any view-frame conversion.
	# Mapping must never normalize an invalid quaternion or invent a missing pose.
	_pose_validator.reset()
	return _pose_validator.submit_snapshot(record, tick, sequence, true)

func _canonical_ship(runtime: Dictionary, tick: int, sequence: int) -> Dictionary:
	# Selected ship.snapshot() deliberately exposes Vector3/Quaternion runtime
	# values and a hull-frame orientation, while actor records are JSON-safe.
	# Adapt these explicit types without changing their values or supplying poses.
	var record: Dictionary = runtime.duplicate(true)
	if not record.has("pose_m"):
		if not runtime.get("position_m") is Vector3 or not runtime.get("orientation") is Quaternion:
			return {"ok": false, "reason": "Vessel snapshot requires an actual hull position and orientation"}
		var q: Quaternion = runtime.orientation
		record["schema_version"] = 1
		record["pose_m"] = {"position_xyz": Registration.array3(runtime.position_m), "quaternion_xyzw": [q.x, q.y, q.z, q.w]}
		for key in ["linear_velocity_m_s", "angular_velocity_rad_s"]:
			if not runtime.get(key) is Vector3:
				return {"ok": false, "reason": "Vessel snapshot requires SI motion vectors"}
			record[key] = Registration.array3(runtime[key])
	var checked: Dictionary = _validate_pose(record, tick, sequence)
	if not checked.ok:
		return checked
	return {"ok": true, "record": record}

func _bind_environment(registration: Dictionary, physical: Dictionary, habitat: Dictionary) -> bool:
	var started: int = Time.get_ticks_usec()
	var path: String = str(registration.manifest)
	if not FileAccess.file_exists(path):
		last_error = "Selected environment is missing: " + path
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		last_error = "Selected environment manifest is invalid: " + path
		return false
	var manifest: Dictionary = parsed.duplicate(true)
	# Preserve source artwork byte-for-byte. Replace ONLY exhibition cue metadata
	# in this runtime copy, so every active effect has a real integrated producer.
	manifest["fx_regions"] = _integrated_regions(str(registration.sector_id), registration.frame, habitat, physical)
	# Adjacent compartments can share a selected architecture pack. Keep its
	# textures/materials resident across that physical boundary; only registration
	# and completed infrastructure bindings change.
	if path != _current_manifest_path:
		var receipt: Dictionary = compositor.load_manifest(manifest)
		if not receipt.get("ok", false):
			last_error = "Layered environment rejected: " + str(receipt.get("errors", []))
			return false
		_current_manifest_path = path
	_registration = registration
	_physical_frame = registration.frame
	current_manifest = manifest
	spatial_fx.set_environment(manifest)
	_rebuild_lights()
	_rebuild_geometry(physical.get("layout", physical.get("layout_snapshot", {})))
	_clear_children(_interaction_root)
	_interaction_nodes.clear()
	_last_interaction_signature = ""
	actor.reset_entity(str(physical.get("actor_record", physical.get("actor", {})).get("entity_id", "player:explorer")))
	# Resetting a presentation buffer is an explicit camera-frame cut. It does
	# not change the physical generation or reauthor the actor's source record.
	ship.reset_entity(str(physical.get("ship", {}).get("entity_id", "spacecraft:player")))
	for presenter: Node3D in _cargo_nodes.values():
		presenter.reset_entity()
	for presenter: Node3D in _equipment_nodes.values():
		presenter.reset_entity()
	_camera_pan = Vector2.ZERO if bool(registration.exterior) else Vector2(0.0, -0.8)
	_camera_target = _camera_pan
	_resize()
	compositor.set_camera_pan(_camera_pan)
	compositor.set_debug_view(_inspection_view)
	set_quality(quality)
	_last_habitat_tick = -1
	_transitions += 1
	_transition_ms = float(Time.get_ticks_usec() - started) / 1000.0
	var id: String = str(current_manifest.get("environment_id", ""))
	if not _environment_history.has(id):
		_environment_history.append(id)
	telemetry.set_context({"mission": "ES-EXPEDITION-004", "environment_id": id,
		"sector_id": registration.sector_id, "quality": quality,
		"projection": current_manifest.get("projection", ""), "surface_view": _inspection_view,
		"motion_source": "completed_physical_snapshots", "simulation_authority": false,
		"phase": "integrated_gameplay", "transition_load_ms": _transition_ms,
		"hardware_acceptance": false})
	environment_changed.emit(id)
	return true

func _integrated_regions(sector_id: String, frame: Transform3D, habitat: Dictionary, physical: Dictionary) -> Array:
	var machine_position: Vector3 = Vector3(0.0, -4.35, -0.25)
	var breach_position: Vector3 = Vector3.ZERO
	var breach_direction: Vector3 = Vector3.RIGHT
	_registered_breach = ""
	for aperture: Dictionary in physical.get("layout", {}).get("apertures", []):
		if str(aperture.get("a", aperture.get("sector_id", ""))) == sector_id and str(aperture.get("b", "vacuum")) == "vacuum":
			breach_position = frame * Registration.vector3(aperture.get("centre_m", []))
			breach_direction = frame.basis * Registration.vector3(aperture.get("direction_xyz", [1.0, 0.0, 0.0]))
			_registered_breach = str(aperture.get("id", ""))
			break
	for point: Dictionary in habitat.get("interaction_points", []):
		if point.get("kind", "") == "service" and str(point.get("sector_id", "")) == sector_id:
			machine_position = frame * Registration.vector3(point.get("world_position_m", []))
			break
	return [
		{"id": "habitat_smoke", "kind": "smoke", "position_m": [0.0, -1.5, -1.0], "extent_m": [22.0, 9.0, 2.0], "intensity": 0.0, "colour": [0.42, 0.47, 0.46], "enabled": true, "source_entity_id": sector_id},
		{"id": "habitat_dust", "kind": "dust", "position_m": [0.0, 0.0, -2.0], "extent_m": [26.0, 12.0, 3.0], "intensity": 0.0, "colour": [0.58, 0.68, 0.70], "enabled": true, "source_entity_id": sector_id},
		{"id": "machine_live", "kind": "light_pulse", "position_m": Registration.array3(machine_position), "extent_m": [1.0, 1.0, 1.0], "intensity": 0.0, "colour": [0.28, 0.60, 0.59], "enabled": true, "source_entity_id": sector_id},
		{"id": "breach_flow", "kind": "steam", "position_m": Registration.array3(breach_position), "direction_xyz": Registration.array3(breach_direction), "extent_m": [0.3, 0.3, 0.3], "intensity": 0.0, "colour": [0.62, 0.73, 0.78], "enabled": not _registered_breach.is_empty(), "source_entity_id": _registered_breach if not _registered_breach.is_empty() else sector_id},
		{"id": "electrical_fault", "kind": "arc", "position_m": Registration.array3(machine_position + Vector3(0.0, 0.5, 0.0)), "extent_m": [1.0, 0.7, 0.5], "intensity": 0.0, "colour": [0.3, 0.72, 1.0], "enabled": true, "source_entity_id": sector_id}
	]

func _refresh_habitat(habitat: Dictionary, force: bool) -> void:
	var simulation: Dictionary = habitat.get("simulation", {})
	var survival: Dictionary = habitat.get("status", habitat.get("gameplay", {})).get("survival", {})
	_suit_lamp_fraction = clampf(float(survival.get("battery_j", 0.0)) / 90000.0, 0.0, 1.0)
	_survey_light.light_energy = 3.4 * _suit_lamp_fraction
	var tick: int = int(simulation.get("tick", habitat.get("tick", -1)))
	if not force and tick == _last_habitat_tick:
		return
	_last_habitat_tick = tick
	var sector_id: String = str(_registration.get("sector_id", ""))
	var compartments: Dictionary = simulation.get("compartments", {})
	var room: Dictionary = compartments.get(sector_id, {})
	_pressure_pa = maxf(0.0, float(room.get("pressure_pa", 0.0)))
	var gas: Dictionary = room.get("gas_mol", {})
	var total_mol: float = 0.0
	for value in gas.values():
		total_mol += maxf(0.0, float(value))
	# This is a labelled smoke display mapping from measured gas inventory.
	# Pressure does not fabricate smoke. Vacuum carries no suspended dust/fog.
	_smoke_fraction = clampf(float(gas.get("smoke", gas.get("Smoke", 0.0))) / maxf(1.0, total_mol) * 12.0, 0.0, 1.0)
	var fire_intensity: float = 0.0
	for fire: Dictionary in simulation.get("fires", {}).values():
		if str(fire.get("compartment_id", "")) == sector_id and bool(fire.get("ignited", false)):
			# Stored fuel is not combustion. Only the solver's completed heat
			# output contributes the stylised thermal/combustion haze display.
			fire_intensity = maxf(fire_intensity, clampf(float(fire.get("last_heat_w", 0.0)) / 6000.0, 0.0, 1.0))
	_smoke_fraction = maxf(_smoke_fraction, fire_intensity * 0.45)
	_habitat_power = 0.0
	var faults: float = 0.0
	var machines: Dictionary = simulation.get("machines", {})
	for machine: Dictionary in machines.values():
		if str(machine.get("compartment_id", "")) != sector_id:
			continue
		_habitat_power = maxf(_habitat_power, clampf(float(machine.get("power_fraction", 0.0)), 0.0, 1.0))
		if float(machine.get("generation_w", 0.0)) > 0.0:
			_habitat_power = maxf(_habitat_power, clampf(float(machine.get("output_w", 0.0)) / float(machine.generation_w), 0.0, 1.0))
		if str(machine.get("operating_state", "")) in ["tripped", "thermal_trip"]:
			faults = maxf(faults, 0.5)
	var flow: float = 0.0
	for connection: Dictionary in simulation.get("connections", {}).values():
		if str(connection.get("id", "")) != _registered_breach or _registered_breach.is_empty():
			continue
		flow = maxf(flow, sqrt(clampf(_pressure_pa / 101325.0, 0.0, 1.0)) * clampf(float(connection.get("open_fraction", 0.0)), 0.0, 1.0))
	spatial_fx.set_region_intensity("habitat_smoke", _smoke_fraction)
	spatial_fx.set_region_intensity("habitat_dust", clampf(_pressure_pa / 101325.0, 0.0, 1.0) * 0.13)
	spatial_fx.set_region_intensity("machine_live", _habitat_power * 0.8)
	spatial_fx.set_region_intensity("breach_flow", flow)
	spatial_fx.set_region_intensity("electrical_fault", faults)
	_inspection.set_requested("volumetric_fog_density", minf(0.025, _smoke_fraction * 0.035) * clampf(_pressure_pa / 101325.0, 0.0, 1.0))
	for index in range(_lights.size()):
		# A faint inherited baked image remains visible; realtime service lamps
		# brighten only when this room's actual machinery receives power.
		_lights[index].light_energy = _light_base_energy[index] * (0.16 + 0.84 * _habitat_power)
	compositor.set_emission_strength(0.35 + 1.3 * _habitat_power)
	for envelope: Dictionary in habitat.get("pressure_requests", []):
		var payload: Dictionary = envelope.get("payload", {})
		var connection_id: String = str(payload.get("connection_id", ""))
		var source_key: String = str(envelope.get("graph_id", "")) + ":" + connection_id + ":" + str(envelope.get("generation", -1))
		if int(envelope.get("sequence", -1)) <= int(_pressure_fences.get(source_key, -1)):
			continue
		var connection: Dictionary = simulation.get("connections", {}).get(connection_id, {})
		if sector_id not in [str(connection.get("a", "")), str(connection.get("b", ""))]:
			continue
		var aperture: Vector3 = Vector3.INF
		var direction: Vector3 = Vector3.RIGHT
		for hatch: Dictionary in _last_physical.get("hatches", []):
			if str(hatch.get("id", "")) == connection_id:
				aperture = _physical_frame * Registration.vector3(hatch.get("centre_m", []))
				var sizes: Array = hatch.get("size_m", [0.2, 2.8])
				direction = Vector3.RIGHT if float(sizes[1]) > float(sizes[0]) else Vector3.UP
				if direction == Vector3.UP:
					var y_a: float = 0.0
					var y_b: float = 0.0
					for sector: Dictionary in habitat.get("world", {}).get("sectors", []):
						if sector.id == hatch.get("a", ""):
							y_a = float(sector.origin_m[1])
						if sector.id == hatch.get("b", ""):
							y_b = float(sector.origin_m[1])
					if y_b < y_a:
						direction = Vector3.DOWN
				if str(payload.get("from_compartment_id", "")) != str(hatch.get("a", "")):
					direction = -direction
				break
		# Unregistered aperture locations are never invented for an event.
		# The scar's separately authored persistent breach indication remains.
		if not aperture.is_finite():
			continue
		var binding: Dictionary = {"position_m": Registration.array3(aperture), "direction_xyz": Registration.array3(_physical_frame.basis * direction),
			"duration_s": 0.25, "environment_id": current_manifest.get("environment_id", "")}
		var adapted: Dictionary = SiblingAdapter.pressure_flow(envelope, binding)
		if adapted.get("accepted", false):
			var result: Dictionary = spatial_fx.apply_event(adapted.event)
			if result.get("accepted", false):
				_pressure_fences[source_key] = int(envelope.sequence)

func _rebuild_lights() -> void:
	_clear_children(_light_root)
	_lights.clear()
	_light_base_energy.clear()
	for descriptor: Dictionary in current_manifest.get("lights", []):
		var light := OmniLight3D.new()
		light.position = Registration.vector3(descriptor.get("position_m", [0.0, 3.0, 4.0]))
		var colour: Array = descriptor.get("color", [0.8, 0.7, 0.5])
		light.light_color = Color(float(colour[0]), float(colour[1]), float(colour[2]))
		light.omni_range = float(descriptor.get("range_m", 12.0))
		var energy: float = float(descriptor.get("energy", 1.0))
		light.light_energy = energy * 0.22
		light.shadow_enabled = quality == "full"
		_light_root.add_child(light)
		_lights.append(light)
		_light_base_energy.append(energy)

func _rebuild_geometry(layout: Dictionary) -> void:
	_clear_children(_geometry_root)
	_clear_children(_debug_root)
	_geometry_records.clear()
	_hatch_nodes.clear()
	var material: Material = RegisteredProps.deck_material()
	if not bool(_registration.exterior):
		# Actual divided deck spans preserve every open shaft. A solid decorative
		# strip over a physical hole would misrepresent the traversal surface.
		for row: Dictionary in layout.get("colliders", []):
			var centre: Vector3 = Registration.vector3(row.get("centre_m", row.get("center_m", [])))
			var size_array: Array = row.get("size_m", [])
			if size_array.size() < 2:
				continue
			var displayed: Vector3 = _physical_frame * centre
			var left: float = maxf(-17.0, displayed.x - float(size_array[0]) * 0.5)
			var right: float = minf(17.0, displayed.x + float(size_array[0]) * 0.5)
			if right <= left or displayed.y < -9.0 or displayed.y > 13.0:
				continue
			_box(_geometry_root, Vector3((left + right) * 0.5, displayed.y, 0.0), Vector3(right - left, float(size_array[1]), 1.6), material)
			RegisteredProps.deck_trim(_geometry_root, left, right, displayed.y, float(size_array[1]))
			if str(row.get("id", "")).contains(":floor"):
				for index in range(int(ceil((right - left) / 0.8))):
					var x: float = left + float(index) * 0.8
					_box(_geometry_root, Vector3(x, displayed.y + float(size_array[1]) * 0.5 + 0.008, 0.0), Vector3(0.035, 0.016, 1.58), material)
		for shaft: Dictionary in layout.get("shafts", []):
			var centre: Vector3 = _physical_frame * Vector3(float(shaft.x_m), (float(shaft.bottom_m) + float(shaft.top_m)) * 0.5, 0.0)
			if absf(centre.x) > 17.0:
				continue
			var bottom: Vector3 = _physical_frame * Vector3(float(shaft.x_m), float(shaft.bottom_m), 0.0)
			var top: Vector3 = _physical_frame * Vector3(float(shaft.x_m), float(shaft.top_m), 0.0)
			RegisteredProps.shaft_rail(_geometry_root, centre, bottom.y, top.y)
	else:
		# Actual berth and airlock positions, transformed by the same rigid frame
		# as the ship and explorer. These rails give exterior EVA readable depth.
		var berth: Vector3 = _physical_frame * Vector3(0.0, 0.0, -27.0)
		var entrance: Vector3 = _physical_frame * Vector3(6.0, 0.0, -30.0)
		_ring(_geometry_root, berth, 0.7, Color("#b19c6a"))
		_ring(_geometry_root, entrance, 1.1, Color("#88bcb1"))
		_box(_geometry_root, (berth + entrance) * 0.5 + Vector3(0.0, -1.1, 0.0), Vector3(3.2, 0.18, 6.2), material)
	var colliders: Array = layout.get("colliders", [])
	for row: Dictionary in colliders:
		var centre: Vector3 = Registration.vector3(row.get("centre_m", row.get("center_m", row.get("position_m", []))))
		var sizes: Array = row.get("size_m", [])
		var size: Vector3 = Vector3(float(sizes[0]), float(sizes[1]), 1.6) if sizes.size() == 2 else Registration.vector3(sizes)
		var displayed: Vector3 = _physical_frame * centre
		if displayed.x < -18.0 or displayed.x > 18.0 or displayed.y < -10.0 or displayed.y > 12.0:
			continue
		if size.length_squared() > 0.0:
			_geometry_records.append(row.duplicate(true))
			_box(_debug_root, displayed, size, _material(Color(0.15, 0.85, 0.72, 0.25), 0.0, true, true))
	_debug_root.visible = _geometry_debug

func _sync_interactions(entries: Array) -> void:
	var visible_entries: Array = []
	for row: Dictionary in entries:
		if str(row.get("sector_id", _registration.sector_id)) != str(_registration.sector_id):
			continue
		if not row.has("position_m") and not row.has("world_position_m"):
			continue
		if bool(row.get("recovered", false)) and str(row.get("kind", "")) in ["resource", "salvage", "cache"]:
			continue
		visible_entries.append(row)
	var stable_descriptors: Array = []
	var physical_ids: Dictionary = {}
	for body: Dictionary in _last_physical.get("cargo", []):
		physical_ids[str(body.get("entity_id", ""))] = true
	for row: Dictionary in visible_entries:
		stable_descriptors.append([row.get("id", ""), row.get("kind", ""), row.get("label", ""),
			row.get("recovered", false), row.get("interpreted", false), physical_ids.has(str(row.get("id", "")))])
	# Reach distances and action explanations change every physical frame. They
	# must not recreate meshes, labels or materials while the player walks.
	var signature: String = JSON.stringify(stable_descriptors)
	if signature == _last_interaction_signature:
		for row: Dictionary in visible_entries:
			var id: String = str(row.get("id", ""))
			if _interaction_nodes.has(id):
				_interaction_nodes[id].position = _physical_frame * Registration.vector3(row.get("world_position_m", row.get("position_m", [])))
		return
	_last_interaction_signature = signature
	_clear_children(_interaction_root)
	_interaction_nodes.clear()
	for row: Dictionary in visible_entries:
		var p: Vector3 = _physical_frame * Registration.vector3(row.get("world_position_m", row.get("position_m", [])))
		if absf(p.x) > 17.0:
			continue
		var id: String = str(row.get("id", ""))
		var kind: String = str(row.get("kind", "machine"))
		var root := Node3D.new()
		root.position = p
		_interaction_root.add_child(root)
		var colour: Color = Color("#74aaa4") if kind in ["discovery", "knowledge", "inspect"] else Color("#c5aa70")
		if kind in ["resource", "salvage", "cache"]:
			# An actual rigid container is rendered once by its physical record.
			# Its interaction anchor contributes only a reachable label.
			if not physical_ids.has(id):
				RegisteredProps.cargo(root)
		elif kind == "construction":
			RegisteredProps.empty_mount(root, Registration.FLOOR_Y - p.y)
		else:
			RegisteredProps.terminal(root, Registration.FLOOR_Y - p.y, kind in ["discovery", "knowledge", "inspect"], colour)
		var marker := Label3D.new()
		marker.text = str(row.get("label", "Service point"))
		marker.font_size = 26
		marker.pixel_size = 0.007
		marker.modulate = colour
		marker.outline_modulate = Color("#071013")
		marker.outline_size = 6
		marker.position = Vector3(0.0, 0.75, 0.05)
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.no_depth_test = false
		root.add_child(marker)
		root.set_meta("interaction_label", marker)
		root.set_meta("label_colour", colour)
		_interaction_nodes[id] = root

func _sync_hatches(entries: Array) -> void:
	if bool(_registration.get("exterior", false)):
		return
	for row: Dictionary in entries:
		var id: String = str(row.get("id", ""))
		var p: Vector3 = _physical_frame * Registration.vector3(row.get("centre_m", row.get("center_m", [])))
		if absf(p.x) > 17.5 or p.y < -10.0 or p.y > 13.0:
			continue
		var size: Array = row.get("size_m", [0.28, 2.8])
		if not _hatch_nodes.has(id):
			var root := Node3D.new()
			root.name = "PhysicalHatch_" + id.replace(":", "_")
			root.position = p
			_geometry_root.add_child(root)
			var dimensions := Vector3(float(size[0]), float(size[1]), 0.32)
			var panel: MeshInstance3D = _box(root, Vector3.ZERO, dimensions, _material(Color("#8d846c"), 0.65))
			panel.name = "ClosedPressurePanel"
			var casing: Material = _material(Color("#354548"), 0.75)
			if float(size[0]) < float(size[1]):
				_box(root, Vector3(0.0, float(size[1]) * 0.5 + 0.10, 0.0), Vector3(0.72, 0.2, 0.5), casing)
			else:
				_box(root, Vector3(float(size[0]) * 0.5 + 0.10, 0.0, 0.0), Vector3(0.2, 0.72, 0.5), casing)
			var lamp: MeshInstance3D = _box(root, Vector3(0.0, 0.0, 0.2), Vector3(0.08, 0.18, 0.025), _material(Color("#bb8a5c"), 0.0, true))
			lamp.name = "PressureInterlockLamp"
			_hatch_nodes[id] = {"root": root, "panel": panel, "lamp": lamp}
		var nodes: Dictionary = _hatch_nodes[id]
		var open: bool = bool(row.get("open", false))
		nodes.panel.visible = not open
		nodes.lamp.visible = not open

func _sync_cargo(records: Variant, tick: int, sequence: int, cut: bool) -> void:
	var entries: Array = ([records] if records.has("entity_id") else records.values()) if records is Dictionary else (records if records is Array else [])
	var visible_ids: Dictionary = {}
	for record: Dictionary in entries:
		if not record.has("entity_id") or not record.has("pose_m"):
			continue
		var domain: String = "3d" if bool(_registration.exterior) else "2d"
		if str(record.get("physics_domain", "")) != domain:
			continue
		var mapped: Dictionary = Registration.map_record(record, _physical_frame)
		var p: Vector3 = Registration.position_of(mapped)
		if absf(p.x) > 21.0 or p.y < -12.0 or p.y > 16.0:
			continue
		var id: String = str(record.entity_id)
		visible_ids[id] = true
		if not _cargo_nodes.has(id):
			var presenter := HybridActor.new()
			_cargo_root.add_child(presenter)
			_cargo_nodes[id] = presenter
		var claimed: bool = bool(record.get("state", {}).get("contents_claimed", false))
		if not _cargo_claimed.has(id) or bool(_cargo_claimed[id]) != claimed:
			var model := Node3D.new()
			RegisteredProps.cargo(model, claimed)
			_cargo_nodes[id].adopt_live_model(model)
			_cargo_claimed[id] = claimed
		var presenter: Node3D = _cargo_nodes[id]
		presenter.submit_snapshot(mapped, tick, sequence, cut)
	for id: String in _cargo_nodes.keys():
		if not visible_ids.has(id):
			var node: Node = _cargo_nodes[id]
			node.queue_free()
			_cargo_nodes.erase(id)
			_cargo_claimed.erase(id)

func _sync_equipment(records: Dictionary, tick: int, sequence: int, cut: bool) -> void:
	var visible_ids: Dictionary = {}
	for record: Dictionary in records.values():
		if bool(_registration.exterior) or str(record.get("physics_domain", "")) != "2d":
			continue
		var mapped: Dictionary = Registration.map_record(record, _physical_frame)
		var p: Vector3 = Registration.position_of(mapped)
		if absf(p.x) > 20.0 or p.y < -12.0 or p.y > 16.0:
			continue
		var id: String = str(record.get("entity_id", ""))
		visible_ids[id] = true
		if not _equipment_nodes.has(id):
			var presenter := HybridActor.new()
			_cargo_root.add_child(presenter)
			var model := Node3D.new()
			RegisteredProps.equipment(model, str(record.get("kind", "equipment")))
			presenter.adopt_live_model(model)
			_equipment_nodes[id] = presenter
		_equipment_nodes[id].submit_snapshot(mapped, tick, sequence, cut)
	for id: String in _equipment_nodes.keys():
		if not visible_ids.has(id):
			_equipment_nodes[id].queue_free()
			_equipment_nodes.erase(id)

func _process(delta: float) -> void:
	if not ready_ok:
		return
	var following_ship: bool = bool(_registration.exterior) and str(_last_physical.get("control_mode", "")) == "ship"
	var focus: Vector3 = ship.position if following_ship else actor.position
	_camera_target = _camera_target_for(focus, bool(_registration.exterior))
	_camera_pan = _camera_pan.lerp(_camera_target, 1.0 - exp(-4.0 * delta))
	compositor.set_camera_pan(_camera_pan)
	_survey_light.position = actor.position + Vector3(0.15, 0.65, 0.65)
	_draw_tether()
	_layout_interaction_labels()

func _camera_target_for(focus: Vector3, exterior: bool) -> Vector2:
	if exterior:
		return Vector2(clampf(focus.x * 0.62, -8.5, 10.0), clampf(focus.y * 0.12, -1.0, 1.0))
	# Quiet deck framing follows genuine ascent and descent outside this band.
	var vertical_travel: float = focus.y + 4.0
	var shaft_pan: float = 0.0 if absf(vertical_travel) <= 0.8 else (vertical_travel - signf(vertical_travel) * 0.8) * 0.85
	return Vector2(clampf(focus.x * 0.22, -2.4, 2.4), -0.8 + clampf(shaft_pan, -13.0, 13.0))

func _layout_interaction_labels() -> void:
	# Prioritize nearby apparatus using completed physical distance. Text can
	# move above its own anchor to avoid overlap; the registered prop never does.
	var candidates: Array = []
	for id: String in _interaction_nodes:
		var node: Node3D = _interaction_nodes[id]
		if _cargo_nodes.has(id):
			node.position = _cargo_nodes[id].position
		var marker: Label3D = node.get_meta("interaction_label", null)
		if marker == null:
			continue
		marker.visible = false
		var distance: float = node.position.distance_to(actor.position)
		if _inspection_view == "lit" and (distance < 5.5 or _geometry_debug):
			candidates.append({"id": id, "node": node, "marker": marker, "distance": distance})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.id) < str(b.id) if is_equal_approx(float(a.distance), float(b.distance)) else float(a.distance) < float(b.distance))
	var occupied: Array[Rect2] = []
	if actor.is_visible_in_tree() and not camera.is_position_behind(actor.global_position):
		var upper: Vector2 = camera.unproject_position(actor.global_position + camera.global_basis.x * 0.65 + camera.global_basis.y * 1.18)
		var lower: Vector2 = camera.unproject_position(actor.global_position - camera.global_basis.x * 0.65 - camera.global_basis.y * 1.18)
		occupied.append(Rect2(upper.min(lower), (upper - lower).abs()).grow(4.0))
	for entry: Dictionary in candidates:
		var marker: Label3D = entry.marker
		var colour: Color = entry.node.get_meta("label_colour")
		colour.a = clampf(1.0 - (float(entry.distance) - 2.4) / 4.8, 0.38, 1.0) if not _geometry_debug else 1.0
		marker.modulate = colour
		var text_size: Vector2 = ThemeDB.fallback_font.get_string_size(marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, marker.font_size) * marker.pixel_size
		for tier in range(4):
			marker.position = Vector3(0.0, 0.75 + float(tier) * 0.50, 0.05)
			var p: Vector3 = marker.global_position
			if camera.is_position_behind(p):
				break
			var anchor: Vector2 = camera.unproject_position(p)
			var pixels_per_m: float = anchor.distance_to(camera.unproject_position(p + camera.global_basis.x))
			var size_px: Vector2 = text_size * pixels_per_m + Vector2(12.0, 12.0)
			var bounds := Rect2(anchor - size_px * 0.5, size_px)
			var overlap: bool = false
			for earlier: Rect2 in occupied:
				if bounds.intersects(earlier):
					overlap = true
					break
			if not overlap or _geometry_debug and tier == 3:
				marker.visible = true
				occupied.append(bounds)
				break

func _draw_tether() -> void:
	_tether_mesh.clear_surfaces()
	if not bool(_tether_state.get("active", false)):
		return
	var start: Vector3 = _physical_frame * Registration.vector3(_tether_state.get("start_m", []))
	var end: Vector3 = _physical_frame * Registration.vector3(_tether_state.get("anchor_m", []))
	var distance: float = start.distance_to(end)
	if distance < 0.0001:
		return
	# Visual sag is bounded by the supplied rope rest length. Neither endpoint
	# can be integrated, shortened or moved by this line renderer.
	var slack: float = maxf(0.0, float(_tether_state.get("rest_length_m", distance)) - distance)
	var sag: float = minf(slack * 0.20, 1.2)
	_tether_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for index in range(17):
		var t: float = float(index) / 16.0
		_tether_mesh.surface_add_vertex(start.lerp(end, t) + Vector3(0.0, -sin(t * PI) * sag, 0.0))
	_tether_mesh.surface_end()

func set_quality(value: String) -> bool:
	if value not in ["performance", "balanced", "full"]:
		return false
	quality = value
	if not is_instance_valid(compositor):
		return true
	compositor.set_quality(value)
	spatial_fx.set_quality(value)
	ship.set_quality(value)
	_survey_light.shadow_enabled = value != "performance"
	for light: OmniLight3D in _lights:
		light.shadow_enabled = value == "full"
	_inspection.set_requested("volumetric_fog_enabled", value == "full")
	get_viewport().msaa_3d = Viewport.MSAA_2X if value == "full" else Viewport.MSAA_DISABLED
	return true

func set_debug_view(value: String) -> bool:
	if value not in DEBUG_VIEWS or not compositor.set_debug_view(value):
		return false
	_inspection_view = value
	_inspection.set_active(value != "lit")
	_refresh_visibility()
	return true

func set_exposure(value: float) -> bool:
	if not is_finite(value) or value < 0.1 or value > 4.0:
		return false
	_inspection.set_requested("tonemap_exposure", value)
	return true

func set_effects_enabled(value: bool) -> void:
	_effects_enabled = value
	_refresh_visibility()

func set_survey_enabled(value: bool) -> void:
	_survey_enabled = value
	_refresh_visibility()

func set_occlusion_assist(value: bool) -> void:
	_occlusion_assist = value
	if is_instance_valid(_occlusion_material):
		_occlusion_material.set_shader_parameter("assistance_enabled", value)

func _attach_occlusion_material(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_overlay = _occlusion_material
	for child in node.get_children():
		_attach_occlusion_material(child)

func set_geometry_debug(value: bool) -> void:
	_geometry_debug = value
	if is_instance_valid(_debug_root):
		_debug_root.visible = value

func set_layer_visible(id: String, value: bool) -> bool:
	return compositor.set_layer_visible(id, value)

func set_camera_zoom(value: float) -> void:
	compositor.set_camera_zoom(clampf(value, 0.65, 1.8))

func _refresh_visibility() -> void:
	if not is_instance_valid(actor):
		return
	var lit: bool = _inspection_view == "lit"
	var actor_record: Dictionary = _last_physical.get("actor_record", _last_physical.get("actor", {}))
	actor.visible = lit and actor_record.get("physics_domain", "none") != "none" and not _completed_actor.is_empty() and str(_last_physical.get("control_mode", "")) != "ship"
	ship.visible = lit and bool(_registration.get("exterior", false)) and not _last_physical.get("ship", {}).is_empty()
	_survey_light.visible = actor.visible and _survey_enabled and _suit_lamp_fraction > 0.0
	_light_root.visible = lit
	_geometry_root.visible = lit
	_interaction_root.visible = lit
	_cargo_root.visible = lit
	_tether.visible = lit
	spatial_fx.set_enabled(lit and _effects_enabled)
	ship.set_effects_enabled(lit and _effects_enabled)

func _resize() -> void:
	if current_manifest.is_empty():
		return
	var size: Vector2 = get_viewport().get_visible_rect().size
	compositor.configure_camera(camera, size.aspect())
	compositor.set_camera_zoom(1.02 if bool(_registration.get("exterior", false)) else 1.12)
	compositor.set_camera_pan(_camera_pan)

func reset_session() -> void:
	# Called only after the application has committed a new game or load.
	_session += 1
	_last_tick = -1
	_last_sequence = -1
	_last_habitat_tick = -1
	_registration = {}
	_completed_actor = {}
	# Cached read-only inputs may share the caller's immutable dictionaries.
	# Rebind our references; clear() would mutate the producer's own snapshot.
	_last_physical = {}
	_last_habitat = {}
	_pressure_fences = {}
	if is_instance_valid(actor):
		actor.reset_entity()
		ship.reset_entity()
		spatial_fx.reset_session()
	ready_ok = false

func snapshot() -> Dictionary:
	return {"ready": ready_ok, "quality": quality, "surface_view": _inspection_view,
		"environment_id": current_manifest.get("environment_id", ""),
		"sector_id": _registration.get("sector_id", ""), "registration_key": _registration.get("key", ""),
		"environment_history": _environment_history.duplicate(), "transitions": _transitions,
		"last_transition_ms": _transition_ms, "accepted_snapshots": _accepted, "rejected_snapshots": _rejected,
		"tick": _last_tick, "sequence": _last_sequence, "session": _session, "last_error": last_error,
		"physical_authority": false, "fixture_motion": false, "camera_pan_m": Registration.array3(Vector3(_camera_pan.x, _camera_pan.y, 0.0)),
		"layered": compositor.get_statistics() if is_instance_valid(compositor) else {},
		"actor": actor.get_statistics() if is_instance_valid(actor) else {},
		"ship": ship.presentation_statistics() if is_instance_valid(ship) else {},
		"effects": spatial_fx.get_statistics() if is_instance_valid(spatial_fx) else {},
		"habitat": {"pressure_pa": _pressure_pa, "power_fraction": _habitat_power, "smoke_display_fraction": _smoke_fraction},
		"registered_colliders": _geometry_records.size(), "physical_cargo": _cargo_nodes.size(),
		"physical_equipment": _equipment_nodes.size(), "suit_lamp_fraction": _suit_lamp_fraction,
		"occlusion_assist": _occlusion_assist,
		"interaction_anchors": _interaction_nodes.size(), "frame_pacing": telemetry.get_summary() if is_instance_valid(telemetry) else {}}

func export_capture(directory: String) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"ok": false, "reason": "Headless execution cannot provide rendered evidence"}
	DirAccess.make_dir_recursive_absolute(directory)
	await RenderingServer.frame_post_draw
	var screenshot: String = directory.path_join("expedition.png")
	var result: Error = get_viewport().get_texture().get_image().save_png(screenshot)
	var file := FileAccess.open(directory.path_join("presentation.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(snapshot(), "\t"))
	var trace: Dictionary = telemetry.write_capture(directory.path_join("frames.json"))
	return {"ok": result == OK and file != null, "image": screenshot, "trace": trace,
		"renderer": RenderingServer.get_current_rendering_method(), "hardware_acceptance": false}

func _reject(reason: String) -> Dictionary:
	_rejected += 1
	last_error = reason
	presentation_rejected.emit(reason)
	return {"ok": false, "reason": reason}

static func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

static func _material(colour: Color, metallic: float, emissive: bool = false, translucent: bool = false) -> Material:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = metallic
	material.roughness = 0.72
	if emissive:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = 0.6
	if translucent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

static func _box(parent: Node3D, position_m: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = dimensions
	instance.mesh = box
	instance.material_override = material
	instance.position = position_m
	parent.add_child(instance)
	return instance

static func _ring(parent: Node3D, position_m: Vector3, radius: float, colour: Color) -> void:
	var instance := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.05
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 8
	instance.mesh = torus
	instance.material_override = _material(colour, 0.65, true)
	instance.position = position_m
	instance.rotation.x = PI * 0.5
	parent.add_child(instance)

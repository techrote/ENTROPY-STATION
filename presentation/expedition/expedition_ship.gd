extends "res://presentation/layered/hybrid_actor_presenter.gd"
## SILT-9 hull artwork bound to the physical donor's -Z bow convention.
## Nozzle emitters are placed at every actual actuator mount, not fixture slots.

const HullModel = preload("res://presentation/exhibition/survey_tug_model.gd")
const VesselDefinitions = preload("res://gameplay/spacecraft/spacecraft_definition.gd")
const SpatialFX = preload("res://presentation/fx/spatial_fx.gd")
const Registration = preload("res://presentation/expedition/registration.gd")

var vessel_id: String = ""
var _hull: Node3D
var _fx: Node3D
var _assembly: Node3D
var _nozzle_ids: Array[String] = []
var _throttles: Dictionary = {}
var _quality: String = "balanced"
var _effects_enabled: bool = true
var _accepted_poses: int = 0
var _energy_available: bool = true

func configure_vessel(id: String) -> Dictionary:
	var definition: Dictionary = VesselDefinitions.make(id)
	if definition.is_empty():
		return {"ok": false, "reason": "Unknown physical vessel definition"}
	vessel_id = id
	_assembly = Node3D.new()
	_assembly.name = "HullAttachmentFrame"
	_hull = HullModel.new()
	_hull.build()
	_assembly.add_child(_hull)
	# Selected SILT geometry: nose +X. Qualified physical hull: bow -Z.
	# Only the visual subtree is scaled; actual actuator offsets remain metres.
	_hull.rotation.y = PI * 0.5
	var dimensions: Vector3 = definition.size_m
	_hull.scale = Vector3(dimensions.z / 4.7, dimensions.y / 2.2, dimensions.x / 1.65)
	_hull.set_thruster_levels(0.0, 0.0)
	_fx = SpatialFX.new()
	_fx.name = "ActualActuatorExhaust"
	_assembly.add_child(_fx)
	var regions: Array = []
	_nozzle_ids.clear()
	_throttles.clear()
	var nozzle_material := StandardMaterial3D.new()
	nozzle_material.albedo_color = Color("#435153")
	nozzle_material.metallic = 0.75
	nozzle_material.roughness = 0.65
	for nozzle: Dictionary in definition.thrusters:
		var id_value: String = str(nozzle.id)
		var position_m: Vector3 = nozzle.position_m
		var exhaust_direction: Vector3 = -(nozzle.direction as Vector3)
		_nozzle_ids.append(id_value)
		_throttles[id_value] = 0.0
		regions.append({"id": id_value, "kind": "thruster", "position_m": Registration.array3(position_m),
			"direction_xyz": Registration.array3(exhaust_direction), "extent_m": [0.18, 0.18, 0.18],
			"intensity": 0.0, "colour": [0.28, 0.65, 0.95], "enabled": true,
			"source_entity_id": "physical-nozzle:" + id_value})
		var mount := MeshInstance3D.new()
		var bell := CylinderMesh.new()
		bell.top_radius = 0.11
		bell.bottom_radius = 0.065
		bell.height = 0.17
		bell.radial_segments = 8
		mount.mesh = bell
		mount.material_override = nozzle_material
		mount.position = position_m
		mount.quaternion = Quaternion(Vector3.UP, exhaust_direction)
		_assembly.add_child(mount)
	var adoption: Dictionary = adopt_live_model(_assembly)
	if not adoption.ok:
		return adoption
	_fx.set_quality(_quality)
	var fx_receipt: Dictionary = _fx.set_environment({"environment_id": "expedition-vessel:" + vessel_id, "fx_regions": regions})
	_fx.set_enabled(_effects_enabled)
	return {"ok": bool(fx_receipt.get("accepted", false)), "vessel_id": vessel_id,
		"nozzles": _nozzle_ids.size(), "hull_to_model_yaw_rad": PI * 0.5,
		"authority": "completed_physical_hull_pose"}

func submit_physical_snapshot(record: Dictionary, tick: int, sequence: int, cut: bool = false) -> Dictionary:
	var id: String = str(record.get("vessel_id", "utility_shuttle"))
	if id != vessel_id:
		var configured: Dictionary = configure_vessel(id)
		if not configured.ok:
			return configured
	var result: Dictionary = submit_snapshot(record, tick, sequence, cut)
	if not result.ok:
		return result
	_accepted_poses += 1
	_energy_available = float(record.get("energy_j", 0.0)) > 0.0
	_hull.set_lamp_enabled(_effects_enabled and _energy_available)
	var current: Dictionary = {}
	for actuation: Dictionary in record.get("thrusters", {}).get("actuations", []):
		var actuator: String = str(actuation.get("id", ""))
		var fraction: float = float(actuation.get("fraction", 0.0))
		if _nozzle_ids.has(actuator) and is_finite(fraction):
			current[actuator] = clampf(fraction, 0.0, 1.0)
	for actuator: String in _nozzle_ids:
		var fraction: float = float(current.get(actuator, 0.0))
		if not is_equal_approx(fraction, float(_throttles[actuator])):
			_fx.set_region_intensity(actuator, fraction)
			_throttles[actuator] = fraction
	return result

func set_quality(value: String) -> bool:
	if value not in ["performance", "balanced", "full"]:
		return false
	_quality = value
	if is_instance_valid(_fx):
		_fx.set_quality(value)
	return true

func set_effects_enabled(value: bool) -> void:
	_effects_enabled = value
	if is_instance_valid(_fx):
		_fx.set_enabled(value)
	if is_instance_valid(_hull):
		_hull.set_lamp_enabled(value and _energy_available)

func presentation_statistics() -> Dictionary:
	return {"vessel_id": vessel_id, "pose": get_statistics(), "accepted_poses": _accepted_poses,
		"bound_actuators": _nozzle_ids.size(), "actuator_throttles": _throttles.duplicate(),
		"hull": _hull.get_statistics() if is_instance_valid(_hull) else {},
		"exhaust": _fx.get_statistics() if is_instance_valid(_fx) else {},
		"fixture_motion": false, "physical_authority": false,
		"registration": "SILT +X nose rotates +90deg Y into physical -Z bow; original hull textures and geometry retained"}

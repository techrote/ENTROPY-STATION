extends RefCounted
## Read-only registration of physical metres to the selected layered collection.
## A view frame is never written back to an actor, ship, habitat or save record.

const FLOOR_Y: float = -5.5
const SECTION_WIDTH: float = 24.0
const ROOM_ART := {
	"dock": "ossuary_conduit", "vestibule": "ossuary_conduit",
	"workshop": "salvage_hangar", "switchroom": "salvage_hangar",
	"coolant_gallery": "ossuary_conduit", "archive": "biomechanical_vault",
	"machine_vault": "biomechanical_vault", "refuge": "pressure_habitat",
	"service_bypass": "pressure_habitat", "scar": "orbital_approach"
}

static func resolve(physical: Dictionary, habitat: Dictionary) -> Dictionary:
	var location: Dictionary = physical.get("location", {})
	var record: Dictionary = physical.get("actor_record", physical.get("actor", {}))
	var domain: String = str(record.get("physics_domain", physical.get("domain", "3d")))
	var exterior: bool = domain == "3d" or str(physical.get("control_mode", "")) in ["ship", "spacecraft", "flight"]
	if exterior:
		# Physical vessels point along -Z. Rotate the complete metre frame so the
		# actual approach reads left to right, retaining Y and all depth separation.
		var frame := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-13.5, -2.0, 0.0))
		return {"ok": true, "key": "exterior", "exterior": true,
			"manifest": "res://content/architecture/orbital_approach/environment.json",
			"sector_id": str(record.get("sector_id", "anchorage:exterior")),
			"frame": frame, "width_m": 38.0, "height_m": 18.0,
			"origin_m": Vector3.ZERO, "section": 0, "alias": "exterior"}
	var sector_id: String = str(location.get("sector_id", habitat.get("current_sector_id", "")))
	var world: Dictionary = habitat.get("world", {})
	var sectors: Array = world.get("sectors", habitat.get("sectors", []))
	var sector: Dictionary = {}
	for candidate: Dictionary in sectors:
		if str(candidate.get("id", "")) == sector_id:
			sector = candidate
			break
	if sector.is_empty():
		return {"ok": false, "reason": "No authored physical sector registration for " + sector_id}
	var origin: Vector3 = vector3(sector.get("origin_m", []))
	var extent: Array = sector.get("extent_m", [14.0, 8.0])
	if extent.size() != 2 or not origin.is_finite() or not is_finite(float(extent[0])) or float(extent[0]) <= 0.0:
		return {"ok": false, "reason": "Invalid physical sector extent"}
	var width: float = float(extent[0])
	var pose: Vector3 = position_of(record)
	var section_count: int = maxi(1, int(ceil(width / SECTION_WIDTH)))
	var section_width: float = width / float(section_count)
	var section: int = clampi(int(floor((pose.x - origin.x) / section_width)), 0, section_count - 1)
	var centre_x: float = origin.x + (float(section) + 0.5) * section_width
	var alias: String = str(sector.get("alias", sector_id.get_slice(":", 1)))
	var art: String = str(ROOM_ART.get(alias, "ossuary_conduit"))
	# Wide bypasses are successive authored presentation bays. The body keeps
	# its continuous physical position while the presentation frame cuts at a bay.
	var frame := Transform3D(Basis.IDENTITY, Vector3(-centre_x, FLOOR_Y - origin.y, -origin.z))
	return {"ok": true, "key": sector_id + ":bay:" + str(section), "exterior": false,
		"manifest": "res://content/architecture/" + art + "/environment.json",
		"sector_id": sector_id, "frame": frame, "width_m": section_width,
		"height_m": float(extent[1]), "origin_m": origin,
		"section": section, "section_count": section_count, "alias": alias,
		"sector": sector.duplicate(true), "centre_x_m": centre_x}

static func map_record(record: Dictionary, frame: Transform3D) -> Dictionary:
	var result: Dictionary = record.duplicate(true)
	var p: Vector3 = position_of(record)
	var q: Quaternion = orientation_of(record)
	var mapped: Vector3 = frame * p
	var rotation: Quaternion = (frame.basis.get_rotation_quaternion() * q).normalized()
	result["schema_version"] = 1
	result["pose_m"] = {"position_xyz": array3(mapped), "quaternion_xyzw": [rotation.x, rotation.y, rotation.z, rotation.w]}
	if result.has("position_m"):
		result["position_m"] = mapped
	if result.has("orientation"):
		result["orientation"] = rotation
	for key in ["linear_velocity_m_s", "angular_velocity_rad_s"]:
		if record.has(key):
			result[key] = array3(frame.basis * vector3(record[key]))
	return result

static func position_of(record: Dictionary) -> Vector3:
	return vector3(record.get("pose_m", {}).get("position_xyz", record.get("position_m", [0.0, 0.0, 0.0])))

static func orientation_of(record: Dictionary) -> Quaternion:
	var value: Variant = record.get("pose_m", {}).get("quaternion_xyzw", record.get("orientation", [0.0, 0.0, 0.0, 1.0]))
	if value is Quaternion:
		return value
	if value is Array and value.size() == 4:
		return Quaternion(float(value[0]), float(value[1]), float(value[2]), float(value[3]))
	return Quaternion.IDENTITY

static func vector3(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.ZERO

static func array3(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

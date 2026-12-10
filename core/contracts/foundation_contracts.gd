extends RefCounted
## ES-FOUNDATION-000: shared pure contract helpers. No solver implementation.

const VERSION: int = 1
const PIXELS_PER_METRE: float = 64.0
const FIXED_PHYSICS_HZ: int = 60
const DOMAIN_NONE: String = "none"
const DOMAIN_2D: String = "2d"
const DOMAIN_3D: String = "3d"

static func is_domain(value: String) -> bool:
	return value in [DOMAIN_NONE, DOMAIN_2D, DOMAIN_3D]

static func metres_to_canvas(value: Vector2) -> Vector2:
	# Canonical local plane uses +Y up, Godot Canvas uses +Y down.
	return Vector2(value.x, -value.y) * PIXELS_PER_METRE

static func canvas_to_metres(value: Vector2) -> Vector2:
	return Vector2(value.x, -value.y) / PIXELS_PER_METRE

static func plane_to_sector(value: Vector2) -> Vector3:
	# Canonical XY plane embedded in sector-local XYZ with z=0.
	return Vector3(value.x, value.y, 0.0)

static func sector_to_plane(value: Vector3) -> Vector2:
	# Projection alone is NOT an ownership transfer or conservation policy.
	return Vector2(value.x, value.y)

static func valid_transition(from_domain: String, to_domain: String) -> bool:
	return is_domain(from_domain) and is_domain(to_domain) and from_domain != to_domain

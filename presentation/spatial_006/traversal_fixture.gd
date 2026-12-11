extends CharacterBody3D
## Built-in Godot collision laboratory fixture, never Rapier or expedition authority.
## Foot-origin actor. The independent capsule resolves authored proxy geometry only.
const Model = preload("res://presentation/exhibition/preview_actor.gd")
const PassageClearance = preload("res://presentation/machinery_006/passage_clearance.gd")
const COLLISION_BIT := 1 << 19
var standing_height_m: float = 1.65
var crouch_height_m: float = 1.0
var radius_m: float = 0.20
var speed_m_s: float = 1.7
var height_m: float = 1.65
var facing: float = 1.0
var crouching: bool = false
var active: bool = true
var fixture_tick: int = 0
var last_collision_count: int = 0
var _shape: CapsuleShape3D
var _collision: CollisionShape3D
var _model: Node3D
var _frame: Node3D
var _plane_z: float = 0.04
var _lamp: OmniLight3D
var _manual_input := Vector2.ZERO
var _jump_requested: bool = false
var _wants_crouch: bool = false
var _ladder: Dictionary = {}
var _tether: Dictionary = {}

func configure(settings: Dictionary, frame: Node3D) -> void:
	standing_height_m = float(settings.height_m)
	crouch_height_m = float(settings.crouch_height_m)
	radius_m = float(settings.radius_m)
	speed_m_s = float(settings.speed_m_s)
	height_m = standing_height_m
	_frame = frame
	_plane_z = float(settings.get("z_m", 0.04))
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.20
	floor_stop_on_slope = true
	floor_constant_speed = true
	safe_margin = PassageClearance.NATIVE_SAFE_MARGIN_M
	collision_layer = COLLISION_BIT
	collision_mask = COLLISION_BIT
	_shape = CapsuleShape3D.new()
	_shape.radius = radius_m
	_shape.height = standing_height_m
	_collision = CollisionShape3D.new()
	_collision.shape = _shape
	_collision.position.y = standing_height_m * 0.5
	add_child(_collision)
	_model = Model.new()
	add_child(_model)
	_model.scale = Vector3.ONE * (standing_height_m / 1.93)
	_lamp = OmniLight3D.new()
	_lamp.name = "FixtureReadabilityLamp"
	_lamp.position = Vector3(0.0, height_m * 0.7, 1.0)
	_lamp.light_color = Color(0.85, 0.91, 1.0)
	_lamp.light_energy = 0.65
	_lamp.omni_range = 2.8
	_lamp.shadow_enabled = false
	add_child(_lamp)

func set_fixture_input(direction: Vector2, jump: bool = false, crouch: bool = false) -> void:
	_manual_input = direction.limit_length(1.0)
	_jump_requested = _jump_requested or jump
	_wants_crouch = crouch

func set_ladder(ladder_art: Dictionary) -> void:
	_ladder = ladder_art.duplicate(true)

func set_tether(anchor_art: Vector3, length_m: float) -> void:
	_tether = {"point": anchor_art, "length_m": maxf(length_m, radius_m * 2.0)}

func clear_tether() -> void:
	_tether.clear()

func set_active(value: bool) -> void:
	active = value
	collision_layer = COLLISION_BIT if active else 0
	collision_mask = COLLISION_BIT if active else 0
	if not active:
		velocity = Vector3.ZERO
		_manual_input = Vector2.ZERO
		_jump_requested = false

func set_lamp_enabled(value: bool) -> void:
	if is_instance_valid(_lamp):
		_lamp.visible = value

func step_fixture(delta: float) -> void:
	if not active or not is_inside_tree() or not is_instance_valid(_frame) or delta <= 0.0:
		return
	fixture_tick += 1
	up_direction = _frame.global_basis.y.normalized()
	_update_crouch(_wants_crouch)
	var local_velocity := _frame.global_basis.inverse() * velocity
	var speed := speed_m_s * (0.52 if crouching else 1.0)
	local_velocity.x = move_toward(local_velocity.x, _manual_input.x * speed, delta * 12.0)
	var on_ladder := not _ladder.is_empty() and absf(_manual_input.y) > 0.01
	if on_ladder:
		var bottom: Vector3 = _ladder.bottom
		var top: Vector3 = _ladder.top
		local_velocity.y = _manual_input.y * speed_m_s * 0.68
		local_velocity.x = clampf((bottom.x - position.x) * 10.0, -speed_m_s, speed_m_s)
		# Ladders must be authored beside an opening, never through an opaque ceiling.
		if position.y >= maxf(bottom.y, top.y) and local_velocity.y > 0.0:
			local_velocity.y = 0.0
		elif position.y <= minf(bottom.y, top.y) and local_velocity.y < 0.0:
			local_velocity.y = 0.0
	else:
		if not is_on_floor():
			local_velocity.y = maxf(local_velocity.y - 9.81 * delta, -18.0)
		elif local_velocity.y < 0.0:
			local_velocity.y = 0.0
		if _jump_requested and is_on_floor() and not crouching:
			local_velocity.y = 3.9
	_jump_requested = false
	local_velocity.z = 0.0
	velocity = _frame.global_basis * local_velocity
	move_and_slide()
	last_collision_count = get_slide_collision_count()
	position.z = _plane_z
	if not _tether.is_empty():
		var anchor: Vector3 = _tether.point
		var displacement := position - anchor
		var distance := displacement.length()
		var limit: float = _tether.length_m
		if distance > limit:
			# Kinematic maximum-length visual fixture. No force, angular momentum or rope solver claim.
			position = anchor + displacement * (limit / distance)
			var outward := displacement / distance
			var current_local := _frame.global_basis.inverse() * velocity
			current_local -= outward * maxf(current_local.dot(outward), 0.0)
			velocity = _frame.global_basis * current_local
	if absf(local_velocity.x) > 0.03:
		facing = signf(local_velocity.x)
	if is_instance_valid(_model):
		_model.call("apply_motion_hint", [local_velocity.x, local_velocity.y, 0.0])

func _update_crouch(requested: bool) -> void:
	if requested == crouching:
		return
	if not requested and not can_stand():
		return
	crouching = requested
	height_m = crouch_height_m if crouching else standing_height_m
	_shape.height = height_m
	_collision.position.y = height_m * 0.5
	_model.scale = Vector3(standing_height_m / 1.93, height_m / 1.93, standing_height_m / 1.93)
	_lamp.position.y = height_m * 0.7

func can_stand() -> bool:
	if not is_inside_tree():
		return true
	var standing := CapsuleShape3D.new()
	standing.radius = radius_m * 0.98
	standing.height = standing_height_m - 0.01
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing
	query.transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, standing_height_m * 0.5 + 0.015, 0.0))
	query.collision_mask = COLLISION_BIT
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func can_place_at(art_position: Vector3, requested_crouch: bool, retiring_bodies: Array[RID] = []) -> bool:
	if not is_inside_tree() or not is_instance_valid(_frame):
		return false
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius_m * 0.98
	var requested_height := crouch_height_m if requested_crouch else standing_height_m
	capsule.height = requested_height - 0.02
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = _frame.global_transform * Transform3D(Basis.IDENTITY, art_position + Vector3(0, requested_height * 0.5 + 0.018, 0))
	query.collision_mask = COLLISION_BIT
	# Staged location admission must still test this candidate's actual shapes.
	# The caller may exclude only the outgoing location's bodies, which remain
	# alive until the transaction commits and otherwise contaminate this query.
	var excluded: Array[RID] = retiring_bodies.duplicate()
	excluded.append(get_rid())
	query.exclude = excluded
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func get_visual_bounds_art() -> AABB:
	## Actual current live-mesh bounds for diagnostic framing evidence, including articulated limbs.
	var aggregate := AABB()
	var first := true
	if not is_instance_valid(_model) or not is_instance_valid(_frame): return aggregate
	for child in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null or not mesh_node.visible: continue
		var box := mesh_node.get_aabb()
		var local_transform := _frame.global_transform.affine_inverse() * mesh_node.global_transform
		for index in 8:
			var corner := local_transform * box.get_endpoint(index)
			if first:
				aggregate = AABB(corner, Vector3.ZERO)
				first = false
			else: aggregate = aggregate.expand(corner)
	return aggregate

func get_fixture_state() -> Dictionary:
	return {
		"adapter": "builtin_godot_collision_fixture", "physics_claim": "laboratory proxy only; not Rapier",
		"position_art_m": [position.x, position.y, position.z],
		"velocity_m_s": [velocity.x, velocity.y, velocity.z],
		"standing_height_m": standing_height_m, "current_height_m": height_m,
		"crouching": crouching, "facing": facing, "on_floor": is_on_floor(),
		"fixture_tick": fixture_tick, "contacts": last_collision_count,
		"tether_fixture": not _tether.is_empty(), "active": active
	}

func restore_fixture_pose(art_position: Vector3, restored_facing: float, restored_crouching: bool) -> void:
	position = art_position
	_plane_z = art_position.z
	velocity = Vector3.ZERO
	facing = signf(restored_facing) if restored_facing != 0 else 1.0
	_update_crouch(restored_crouching)
	reset_physics_interpolation()

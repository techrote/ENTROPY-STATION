extends Node3D
## ES-006 registered spatial authoring adapter and explicitly labelled collision fixture.
## Production authority remains outside presentation. Commands are requests only.
signal layout_loaded(environment_id: String)
signal interaction_requested(anchor_id: String, machinery_id: String, command: String)
signal transition_requested(target_environment_id: String, target_anchor_id: String, outgoing_pose: Dictionary)
signal fixture_recovered(reason: String)
signal interaction_focus_changed(anchor: Dictionary)

const Guard = preload("res://presentation/spatial_006/layout_guard.gd")
const SavedPose = preload("res://presentation/spatial_006/saved_pose_guard.gd")
const Actor = preload("res://presentation/spatial_006/traversal_fixture.gd")
const PassageClearance = preload("res://presentation/machinery_006/passage_clearance.gd")
const COLLISION_BIT := 1 << 19
var _layout: Dictionary = {}
var _frame: Node3D
var _actor: CharacterBody3D
var _diagnostics: Node3D
var _renderer: Node3D
var _input_enabled: bool = true
var _fixture_authority: bool = true
var _debug_visible: bool = false
var _camera_follow: bool = true
var _camera_pan := Vector2.ZERO
var _camera_policy: Dictionary = {}
var _obstacles: Dictionary = {}
var _gate_passability: Dictionary = {}
var _gate_geometry: Dictionary = {}
var _gate_states: Dictionary = {}
var _anchor_positions: Dictionary = {}
var _anchor_records: Dictionary = {}
var _light_nodes: Array[OmniLight3D] = []
var _last_focus: String = ""
var _generation: int = 0
var _last_error: String = ""
var _external_binding: Dictionary = {}
var _external_tick: int = -1
var _external_sequence: int = -1
var _jump_latch: bool = false
var _manual_controls: Dictionary = {}
var _tether_anchor: String = ""

func load_layout(source: Variant, renderer: Node3D = null) -> Dictionary:
	var checked := Guard.read(source)
	if not checked.ok:
		return checked
	var layout: Dictionary = checked.layout
	if is_instance_valid(renderer):
		var manifest: Dictionary = renderer.call("get_manifest")
		if manifest.get("environment_id", "") != layout.environment_id:
			return {"ok": false, "errors": ["Spatial sidecar does not match the visible environment identity."], "warnings": checked.warnings}
		var expected_extent: Array = manifest.get("extent_m", [])
		if expected_extent.size() != 2 or absf(float(expected_extent[0]) - float(layout.extent_m[0])) > 0.0001 or absf(float(expected_extent[1]) - float(layout.extent_m[1])) > 0.0001:
			return {"ok": false, "errors": ["Spatial sidecar and rendered camera-plane extent disagree."], "warnings": checked.warnings}
	# Validation completes before retiring the previous collision and visible fixture.
	clear_layout()
	_layout = layout
	_renderer = renderer
	_generation += 1
	_frame = Node3D.new()
	_frame.name = "RegisteredSpatialFrame"
	if is_instance_valid(_renderer):
		var origin: Vector3 = _renderer.call("art_to_sector", Vector3.ZERO)
		var right: Vector3 = _renderer.call("art_to_sector", Vector3.RIGHT)
		var up: Vector3 = _renderer.call("art_to_sector", Vector3.UP)
		var front: Vector3 = _renderer.call("art_to_sector", Vector3.BACK)
		_frame.transform = Transform3D(Basis(right - origin, up - origin, front - origin), origin)
	add_child(_frame)
	_diagnostics = Node3D.new()
	_diagnostics.name = "SpatialDiagnostics"
	_diagnostics.visible = _debug_visible
	_frame.add_child(_diagnostics)
	for surface in _layout.get("surfaces", []):
		_build_proxy(surface, false)
	for obstacle in _layout.get("obstacles", []):
		_build_proxy(obstacle, true)
	for anchor in _layout.get("anchors", []):
		var at := pixel_to_art(_v2(anchor.position_px), float(anchor.get("z_m", 0.04)))
		_anchor_positions[anchor.id] = at
		_anchor_records[anchor.id] = anchor.duplicate(true)
		_anchor_gizmo(at, str(anchor.id), _anchor_colour(str(anchor.kind)), float(anchor.get("reach_m", 0.0)))
		if anchor.kind == "light":
			var lamp := OmniLight3D.new()
			lamp.position = at
			lamp.light_color = Color.from_string(str(anchor.get("colour", "#ffcf92")), Color.WHITE)
			lamp.light_energy = clampf(float(anchor.get("energy", 0.5)), 0, 8)
			lamp.omni_range = clampf(float(anchor.get("range_m", 3.0)), 0.1, 30)
			lamp.shadow_enabled = bool(anchor.get("shadow", false))
			_frame.add_child(lamp)
			_light_nodes.append(lamp)
	for volume in _layout.get("volumes", []):
		var rect: Array = volume.rect_px
		var first := pixel_to_art(Vector2(rect[0], rect[1]), float(volume.get("z_m", 0.14)))
		var second := pixel_to_art(Vector2(rect[0] + rect[2], rect[1] + rect[3]), float(volume.get("z_m", 0.14)))
		_line([first, Vector3(second.x, first.y, first.z), second, Vector3(first.x, second.y, first.z), first], Color(0.7, 0.4, 0.9, 0.65))
	for region in _layout.get("fx_regions", []):
		_anchor_gizmo(pixel_to_art(_v2(region.position_px),float(region.z_m)),str(region.id),Color(0.55,0.78,1.0),0.0)
	for ladder in _layout.get("ladders", []):
		_line([pixel_to_art(_v2(ladder.bottom_px), 0.18), pixel_to_art(_v2(ladder.top_px), 0.18)], Color(0.98, 0.68, 0.24))
	_actor = Actor.new()
	_actor.name = "BuiltinCollisionFixture"
	_frame.add_child(_actor)
	_actor.call("configure", _layout.actor, _frame)
	_actor.position = pixel_to_art(_v2(_layout.actor.spawn_px), float(_layout.actor.get("z_m", 0.04)))
	_actor.call("set_active", _fixture_authority)
	_external_binding.clear()
	_external_tick = -1
	_external_sequence = -1
	_camera_pan = Vector2.ZERO
	_refresh_camera_policy()
	_initialize_actor_framing()
	layout_loaded.emit(str(_layout.environment_id))
	return {"ok": true, "errors": [], "warnings": checked.warnings, "environment_id": _layout.environment_id, "fixture": "builtin_godot_collision_fixture", "generation": _generation}

func clear_layout() -> void:
	if is_instance_valid(_actor):
		_actor.call("set_active", false)
	if is_instance_valid(_frame):
		_frame.visible = false
		for body in _obstacles.values():
			if is_instance_valid(body):
				body.collision_layer = 0
		if _frame.get_parent() == self:
			remove_child(_frame)
		_frame.queue_free()
	_frame = null
	_actor = null
	_diagnostics = null
	_layout.clear()
	_obstacles.clear()
	_gate_passability.clear()
	_gate_geometry.clear()
	_gate_states.clear()
	_anchor_positions.clear()
	_anchor_records.clear()
	_light_nodes.clear()
	_last_focus = ""
	_tether_anchor = ""

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_actor) or not _fixture_authority:
		return
	var axis := Vector2.ZERO
	var crouch := false
	var focus := get_viewport().gui_get_focus_owner()
	var typing: bool = focus is LineEdit or focus is TextEdit or focus is SpinBox
	if _input_enabled and not typing:
		axis = Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)))
		crouch = Input.is_physical_key_pressed(KEY_CTRL)
	if not _manual_controls.is_empty():
		axis = _manual_controls.get("axis", Vector2.ZERO)
		crouch = bool(_manual_controls.get("crouch", false))
	_actor.call("set_fixture_input", axis, _jump_latch, crouch)
	_jump_latch = false
	_actor.call("set_ladder", _nearby_ladder())
	_actor.call("step_fixture", delta)
	var at: Vector2 = art_to_pixel(_actor.position)
	var width: float = float(_layout.image_size_px[0])
	var height: float = float(_layout.image_size_px[1])
	if at.x < -100 or at.x > width + 100 or at.y > height + 160 or at.y < -height:
		teleport_to_anchor("entry")
		fixture_recovered.emit("Fixture left the authored route; returned to the entry anchor.")
	var nearest := get_nearest_interaction()
	var focus_id := str(nearest.get("id", "")) if nearest.get("in_reach", false) else ""
	if focus_id != _last_focus:
		_last_focus = focus_id
		interaction_focus_changed.emit(nearest)

func _process(delta: float) -> void:
	if _layout.is_empty() or not is_instance_valid(_actor) or not is_instance_valid(_renderer) or not _camera_follow:
		return
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	if not _camera_policy.has("aspect") or absf(float(_camera_policy.aspect) - aspect) > 0.0001:
		_refresh_camera_policy()
	var target := _actor_camera_target()
	_camera_pan = _camera_pan.lerp(target, 1.0 - exp(-delta * 5.0))
	# Smooth follow has an actor-sized hard safety window, without pixel rounding.
	_camera_pan = _keep_actor_inside(_camera_pan)
	_renderer.call("set_camera_pan", _camera_pan)

func _unhandled_key_input(event: InputEvent) -> void:
	if not _input_enabled or not _fixture_authority or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_SPACE:
			_jump_latch = true
			get_viewport().set_input_as_handled()
		KEY_F:
			request_nearest_interaction()
			get_viewport().set_input_as_handled()
		KEY_T:
			toggle_nearest_tether()
			get_viewport().set_input_as_handled()

func _build_proxy(record: Dictionary, obstacle: bool) -> void:
	var body := StaticBody3D.new()
	body.name = str(record.id).validate_node_name()
	body.collision_layer = COLLISION_BIT if _fixture_authority and bool(record.get("fixture_collision", true)) else 0
	body.collision_mask = COLLISION_BIT if _fixture_authority and bool(record.get("fixture_collision", true)) else 0
	body.set_meta("spatial_record", record.duplicate(true))
	_frame.add_child(body)
	_obstacles[record.id] = body
	var points: Array = record.points_px
	var thickness: float = float(record.get("thickness_m", 0.08))
	var z: float = float(record.get("z_m", 0.04))
	for index in range(1, points.size()):
		var a := pixel_to_art(_v2(points[index - 1]), z)
		var b := pixel_to_art(_v2(points[index]), z)
		var offset := b - a
		var shape := BoxShape3D.new()
		shape.size = Vector3(offset.length() + 0.015, thickness, clampf(float(record.get("depth_m", 1.0)), 0.05, 4.0))
		var collision := CollisionShape3D.new()
		collision.shape = shape
		var angle := atan2(offset.y, offset.x)
		collision.rotation.z = angle
		var normal := Vector3(-sin(angle), cos(angle), 0.0)
		var side := str(record.get("solid_side", "center" if obstacle else "below"))
		collision.position = (a + b) * 0.5 + normal * thickness * (0.5 if side == "above" else (-0.5 if side == "below" else 0.0))
		body.add_child(collision)
	var vertices: Array[Vector3] = []
	for point in points:
		vertices.append(pixel_to_art(_v2(point), 0.24))
	_line(vertices, Color(1.0, 0.35, 0.27) if obstacle else Color(0.25, 0.95, 0.67))

func _line(points: Array, colour: Color) -> void:
	if points.size() < 2:
		return
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	material.no_depth_test = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, material)
	for point in points:
		mesh.surface_add_vertex(point)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_diagnostics.add_child(node)

func _anchor_gizmo(at: Vector3, label: String, colour: Color, reach: float) -> void:
	_line([at + Vector3(-0.09, 0, 0.16), at + Vector3(0.09, 0, 0.16)], colour)
	_line([at + Vector3(0, -0.09, 0.16), at + Vector3(0, 0.09, 0.16)], colour)
	if reach > 0:
		var ring: Array[Vector3] = []
		for index in 33:
			var angle := TAU * float(index) / 32.0
			ring.append(at + Vector3(cos(angle) * reach, sin(angle) * reach, 0.16))
		_line(ring, Color(colour, 0.35))
	var text := Label3D.new()
	text.text = label
	text.font_size = 24
	text.pixel_size = 0.0028
	text.position = at + Vector3(0, 0.13, 0.20)
	text.modulate = colour
	text.no_depth_test = true
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_diagnostics.add_child(text)

func _anchor_colour(kind: String) -> Color:
	match kind:
		"interaction": return Color(1.0, 0.78, 0.24)
		"entry", "exit": return Color(0.31, 0.74, 1.0)
		"tether", "docking": return Color(0.87, 0.48, 1.0)
		_: return Color(0.75, 0.85, 0.82)

func get_nearest_interaction() -> Dictionary:
	if not is_instance_valid(_actor):
		return {}
	var hand := _actor.position + Vector3(0, float(_actor.get("height_m")) * 0.55, 0)
	var best: Dictionary = {}
	var closest := INF
	for id in _anchor_records:
		var anchor: Dictionary = _anchor_records[id]
		if anchor.kind not in ["interaction", "entry", "exit", "inspection", "route_link"] or not _anchor_available(anchor):
			continue
		var distance: float = hand.distance_to(_anchor_positions[id])
		if distance < closest:
			closest = distance
			best = anchor.duplicate(true)
			best["distance_m"] = distance
			best["in_reach"] = distance <= float(anchor.get("reach_m", 1.2))
			var passage := _passage_admission(str(anchor.id))
			best["passage_available"] = passage.ok
			if not passage.ok:
				best["blocked_reason"] = passage.reason
				best["required_machine_id"] = passage.required_machine_id
	return best

func request_nearest_interaction() -> Dictionary:
	if not _fixture_authority:
		return {"ok": false, "reason": "External actor authority owns interaction validation."}
	var nearest := get_nearest_interaction()
	if nearest.is_empty() or not nearest.get("in_reach", false):
		return {"ok": false, "reason": "Move within the authored interaction reach."}
	return request_anchor(str(nearest.id))

func request_anchor(anchor_id: String) -> Dictionary:
	if not _fixture_authority:
		return {"ok": false, "reason": "External authority owns reach and interaction commands."}
	if not _anchor_records.has(anchor_id) or not is_instance_valid(_actor):
		return {"ok": false, "reason": "Unknown anchor or no actor."}
	var anchor: Dictionary = _anchor_records[anchor_id]
	if not _anchor_available(anchor):
		return {"ok": false, "reason": "Anchor belongs to another authored traversal lane."}
	var hand := _actor.position + Vector3(0, float(_actor.get("height_m")) * 0.55, 0)
	if hand.distance_to(_anchor_positions[anchor_id]) > float(anchor.get("reach_m", 1.2)):
		return {"ok": false, "reason": "Out of reach."}
	var admission := _passage_admission(anchor_id)
	if not admission.ok:
		return admission
	if anchor.kind == "route_link":
		return _request_lane_link(anchor)
	for connection in _layout.get("connections", []):
		if connection.anchor_id == anchor_id:
			transition_requested.emit(str(connection.target_environment_id), str(connection.target_anchor_id), get_actor_pose())
			return {"ok": true, "kind": "transition_request", "anchor_id": anchor_id}
	if anchor.kind == "interaction":
		interaction_requested.emit(anchor_id, str(anchor.machinery_id), str(anchor.command))
		return {"ok": true, "kind": "command_request", "anchor_id": anchor_id}
	return {"ok": true, "kind": "inspection", "anchor": anchor.duplicate(true)}

func get_passage_admission(anchor_id: String) -> Dictionary:
	## Use the same accepted-state gate for outgoing requests and destination arrivals.
	if not _anchor_records.has(anchor_id):
		return {"ok": false, "reason": "Unknown passage anchor."}
	return _passage_admission(anchor_id)

func _passage_admission(anchor_id: String) -> Dictionary:
	var admitted := get_gate_passability()
	var anchor_required := str(_anchor_records.get(anchor_id, {}).get("required_machine_id", ""))
	if not anchor_required.is_empty() and not admitted.get(anchor_required, false):
		return {"ok": false, "kind": "blocked_passage", "reason": "The destination passage requires an accepted open state.", "anchor_id": anchor_id, "required_machine_id": anchor_required}
	for connection in _layout.get("connections", []):
		if connection.anchor_id != anchor_id:
			continue
		var required := str(connection.get("required_machine_id", ""))
		if not required.is_empty() and not admitted.get(required, false):
			return {"ok": false, "kind": "blocked_passage", "reason": "The connected passage requires an accepted open state.", "anchor_id": anchor_id, "required_machine_id": required}
	return {"ok": true}

func configure_gate_clearance(package: Dictionary) -> Dictionary:
	## Bind measured art/capsule metadata before applying completed snapshots.
	var geometry: Dictionary = {}
	for definition: Dictionary in package.get("mechanisms", []):
		var checked: Dictionary = PassageClearance.validate_definition(definition)
		if not checked.ok:
			return checked
		var value: Dictionary = checked.geometry
		if value.is_empty():
			continue
		var binding: Dictionary = value.binding
		if _layout.image_size_px != binding.dimensions_px or _layout.extent_m != binding.extent_m:
			return {"ok": false, "reason": "Active spatial frame differs from measured gate clearance."}
		for field: String in ["height_m", "crouch_height_m", "radius_m", "z_m"]:
			if _layout.actor.get(field) != binding.standing_capsule[field]:
				return {"ok": false, "reason": "Active capsule differs from measured gate clearance."}
		if not _obstacles.has(binding.gate_id):
			return {"ok": false, "reason": "Measured passage proxy is absent from the active layout."}
		var record: Dictionary = _obstacles[binding.gate_id].get_meta("spatial_record", {})
		if record.get("points_px") != binding.gate_points_px or record.get("machinery_id") != definition.id:
			return {"ok": false, "reason": "Active passage proxy differs from measured gate clearance."}
		var supporting_floor: Dictionary = {}
		for surface: Dictionary in _layout.get("surfaces", []):
			if surface.id == binding.support_surface.id:
				supporting_floor = surface
		if supporting_floor != binding.support_surface:
			return {"ok": false, "reason": "Active supporting floor differs from measured gate clearance."}
		geometry[str(definition.id)] = value.duplicate(true)
	_gate_geometry = geometry
	for machine_id: String in geometry:
		var value: Dictionary = geometry[machine_id]
		if value.model != "overhead_boundary":
			continue
		var body: StaticBody3D = _obstacles[value.binding.gate_id]
		var record: Dictionary = body.get_meta("spatial_record", {})
		var gate_x := float(value.binding.gate_points_px[0][0])
		var top_px := float(value.binding.gate_points_px[1][1])
		# The actual collision edge follows the registered hem. The route's
		# one-pixel admission allowance covers native contact margin; it is not
		# an extra invisible strip on the collider. It remains overhead when
		# a crouched actor can pass, so native can_stand still sees the membrane.
		var bottom := pixel_to_art(Vector2(gate_x, float(value.rest_boundary_px)), float(record.z_m))
		var top := pixel_to_art(Vector2(gate_x, top_px), float(record.z_m))
		var collision := body.get_child(0) as CollisionShape3D
		var shape := BoxShape3D.new()
		shape.size = Vector3(float(record.get("thickness_m", 0.06)), absf(top.y - bottom.y), float(record.get("depth_m", 0.6)))
		collision.shape = shape
		collision.rotation = Vector3.ZERO
		collision.position = (top + bottom) * 0.5
		collision.force_update_transform()
		body.set_meta("overhead_gate", true)
		body.force_update_transform()
	return {"ok": true}

func apply_gate_state(machinery_id: String, passable: bool, accepted_state: Dictionary = {}) -> int:
	## Read-only projection of an accepted external/fixture-authority state; never command acceptance.
	_gate_passability[machinery_id] = passable
	if not accepted_state.is_empty():
		_gate_states[machinery_id] = accepted_state.duplicate(true)
	var changed := 0
	for body in _obstacles.values():
		var record: Dictionary = body.get_meta("spatial_record", {})
		if str(record.get("machinery_id", "")) == machinery_id:
			var physically_disabled := passable
			if body.get_meta("overhead_gate", false) and _gate_states.has(machinery_id):
				var state: Dictionary = _gate_states[machinery_id]
				var binding: Dictionary = _gate_geometry[machinery_id].binding
				var travel: Array = binding.translation_m
				body.position = Vector3(float(travel[0]), float(travel[1]), float(travel[2])) * float(state.get("position_fraction", 0.0))
				body.force_update_transform()
				physically_disabled = not bool(state.get("installed", true))
			body.collision_layer = 0 if physically_disabled or not _fixture_authority or not record.get("fixture_collision", true) else COLLISION_BIT
			body.set_meta("passable", physically_disabled)
			changed += 1
	return changed

func set_fixture_authority(enabled: bool) -> void:
	_fixture_authority = enabled
	if is_instance_valid(_actor):
		_actor.call("set_active", enabled)
	for body in _obstacles.values():
		body.collision_layer = COLLISION_BIT if enabled and not body.get_meta("passable", false) and body.get_meta("spatial_record", {}).get("fixture_collision", true) else 0
		body.collision_mask = COLLISION_BIT if enabled else 0

func bind_external_source(binding: Dictionary) -> Dictionary:
	if _fixture_authority:
		return {"ok": false, "reason": "Disable fixture authority before binding an external source."}
	for field in ["entity_id", "sector_id"]:
		if not binding.get(field) is String or str(binding[field]).strip_edges().is_empty() or str(binding[field]).length() > 160:
			return {"ok": false, "reason": "External binding needs nonempty entity_id and sector_id."}
	if not binding.get("generation") is int or binding.generation < 0:
		return {"ok": false, "reason": "External generation must be a nonnegative integer."}
	_external_binding = {"entity_id": binding.entity_id, "sector_id": binding.sector_id, "generation": binding.generation}
	_external_tick = -1
	_external_sequence = -1
	return {"ok": true, "binding": _external_binding.duplicate(true)}

func apply_external_pose(snapshot: Dictionary) -> Dictionary:
	if _fixture_authority or not is_instance_valid(_actor) or _external_binding.is_empty():
		return {"ok": false, "reason": "Disable fixture authority and bind the external source before applying snapshots."}
	for field in ["entity_id", "sector_id", "generation"]:
		if snapshot.get(field) != _external_binding[field] or typeof(snapshot.get(field)) != typeof(_external_binding[field]):
			return {"ok": false, "reason": "External identity, sector or generation mismatch."}
	var position_value: Variant = snapshot.get("position_art_m")
	if not position_value is Array or position_value.size() != 3:
		return {"ok": false, "reason": "External pose requires position_art_m."}
	for value in position_value:
		if not (value is float or value is int) or not is_finite(float(value)):
			return {"ok": false, "reason": "External pose must be finite."}
	if not snapshot.get("tick") is int or not snapshot.get("sequence") is int:
		return {"ok": false, "reason": "External tick and sequence must be integers, without coercion."}
	var tick: int = snapshot.tick
	var sequence: int = snapshot.sequence
	if tick < 0 or sequence < 0 or tick < _external_tick or (tick == _external_tick and sequence <= _external_sequence):
		return {"ok": false, "reason": "Stale or unordered external pose."}
	var facing_value: Variant = snapshot.get("facing", 1.0)
	if not (facing_value is float or facing_value is int) or not is_finite(float(facing_value)) or not snapshot.get("crouching", false) is bool:
		return {"ok": false, "reason": "External facing must be finite and crouching boolean."}
	_external_tick = tick
	_external_sequence = sequence
	_actor.call("restore_fixture_pose", Vector3(position_value[0], position_value[1], position_value[2]), float(facing_value), bool(snapshot.get("crouching", false)))
	return {"ok": true, "authority": "external", "tick": tick, "sequence": sequence, "binding": _external_binding.duplicate(true)}

func get_actor_pose() -> Dictionary:
	if not is_instance_valid(_actor):
		return {}
	var state: Dictionary = _actor.call("get_fixture_state")
	state["schema_version"] = 1
	state["environment_id"] = _layout.environment_id
	state["generation"] = _generation
	state["authority"] = "laboratory_fixture" if _fixture_authority else "external_snapshot"
	state["lane"] = _current_lane()
	return state

static func inspect_saved_pose(layout_source: Variant, saved: Dictionary, accepted_gate_passability: Dictionary = {}) -> Dictionary:
	return SavedPose.inspect(layout_source,saved,accepted_gate_passability)

static func project_gate_passability(package: Dictionary, snapshots: Dictionary, saved_pose: Dictionary) -> Dictionary:
	## Dormant admission derives from the saved stance, never the outgoing actor.
	var result: Dictionary = {}
	for definition: Dictionary in package.get("mechanisms", []):
		var machine_id := str(definition.id)
		var state: Dictionary = snapshots.get(machine_id, {}).get("state", {})
		var checked: Dictionary = PassageClearance.validate_definition(definition)
		result[machine_id] = _clearance_admits(checked.get("geometry", {}), state, bool(saved_pose.get("crouching", false))) if checked.ok else false
	return result

static func _clearance_admits(geometry: Dictionary, state: Dictionary, crouching: bool) -> bool:
	if geometry.is_empty():
		return bool(state.get("passable", false))
	if not state.get("installed", true):
		return true
	var capsule: Dictionary = geometry.binding.standing_capsule
	var height := float(capsule.crouch_height_m if crouching else capsule.height_m)
	var threshold := PassageClearance.threshold_for_height(geometry, height)
	return is_finite(threshold) and float(state.get("position_fraction", 0.0)) >= threshold

func get_gate_passability(saved_pose: Dictionary = {}) -> Dictionary:
	var result := _gate_passability.duplicate()
	var pose: Dictionary = get_actor_pose() if saved_pose.is_empty() else saved_pose
	for machine_id: String in _gate_geometry:
		if _gate_states.has(machine_id):
			result[machine_id] = _clearance_admits(_gate_geometry[machine_id], _gate_states[machine_id], bool(pose.get("crouching", false)))
	return result

func get_passage_clearance_label(machine_id: String) -> String:
	if not _gate_geometry.has(machine_id) or not _gate_states.has(machine_id):
		return ""
	var geometry: Dictionary = _gate_geometry[machine_id]
	var state: Dictionary = _gate_states[machine_id]
	if _clearance_admits(geometry, state, false):
		return "Passage clear"
	if _clearance_admits(geometry, state, true):
		return "Crouched passage clear" if get_actor_pose().get("crouching", false) else "Crouch to pass"
	return "Passage obstructed"

func get_gate_occupancy(machinery_id: String) -> Dictionary:
	## An input to the owning laboratory/physical authority, never automatic command acceptance.
	if not is_instance_valid(_actor) or not _fixture_authority:
		return {"ok": false, "reason": "No active local collision fixture."}
	var proxy_ids: Array[String] = []
	for record in _layout.get("surfaces", []) + _layout.get("obstacles", []):
		if record.get("machinery_id", "") == machinery_id and record.get("fixture_collision", true):
			proxy_ids.append(str(record.id))
	if proxy_ids.is_empty():
		return {"ok": false, "reason": "No authored collision proxy for this machine."}
	var closed := get_gate_passability()
	closed[machinery_id] = false
	var inspected := SavedPose.inspect(_layout, get_actor_pose(), closed)
	var occupied: bool = not inspected.ok and str(inspected.get("proxy_id", "")) in proxy_ids
	return {"ok": true, "occupied": occupied, "machine_id": machinery_id, "proxy_ids": proxy_ids, "authority": "builtin_godot_collision_fixture_observation"}

func restore_actor_pose(saved: Dictionary, retiring_bodies: Array[RID] = []) -> Dictionary:
	var admission := SavedPose.inspect(_layout,saved,get_gate_passability(saved))
	if not admission.ok:return admission
	if not is_instance_valid(_actor) or not _fixture_authority or saved.get("environment_id") != _layout.get("environment_id"):
		return {"ok": false, "reason": "Fixture authority and matching environment required for local restoration."}
	var position_value: Variant = saved.get("position_art_m")
	if not position_value is Array or position_value.size() != 3:
		return {"ok": false, "reason": "Malformed saved position."}
	for value in position_value:
		if not (value is float or value is int) or not is_finite(float(value)):
			return {"ok": false, "reason": "Nonfinite saved position."}
	var point := Vector3(position_value[0], position_value[1], position_value[2])
	var px := art_to_pixel(point)
	if px.x < 0 or px.x > float(_layout.image_size_px[0]) or px.y < 0 or px.y > float(_layout.image_size_px[1]) + 8 or not _valid_actor_plane(point.z):
		return {"ok": false, "reason": "Saved pose outside authored bounds or actor plane."}
	var facing_value: Variant = saved.get("facing", 1.0)
	if not (facing_value is float or facing_value is int) or not is_finite(float(facing_value)) or not saved.get("crouching", false) is bool:
		return {"ok": false, "reason": "Saved facing must be finite and crouching boolean."}
	if not _actor.call("can_place_at", point, bool(saved.get("crouching", false)), retiring_bodies):
		return {"ok": false, "reason": "Restored capsule overlaps authored collision geometry."}
	_actor.call("restore_fixture_pose", point, float(facing_value), bool(saved.get("crouching", false)))
	_initialize_actor_framing()
	return {"ok": true, "authority": "laboratory_fixture"}

func teleport_to_anchor(anchor_id: String, facing: float = 1.0, retiring_bodies: Array[RID] = []) -> bool:
	if not is_instance_valid(_actor) or not _fixture_authority or not is_finite(facing):
		return false
	if not _anchor_records.has(anchor_id) or not _passage_admission(anchor_id).ok:
		return false
	var anchor: Dictionary = _anchor_records[anchor_id]
	var z: float = float(anchor.get("arrival_z_m", _layout.actor.get("z_m", 0.04)))
	var target := pixel_to_art(_v2(anchor.get("arrival_foot_px", _layout.actor.spawn_px)), z)
	var crouch: bool = anchor.get("arrival_crouch", false)
	var pose := get_actor_pose()
	pose.position_art_m = [target.x, target.y, target.z]
	pose.facing = facing
	pose.crouching = crouch
	pose.erase("lane")
	if not SavedPose.inspect(_layout, pose, get_gate_passability(pose)).ok or not _actor.call("can_place_at", target, crouch, retiring_bodies):
		return false
	_actor.call("restore_fixture_pose", target, facing, crouch)
	_initialize_actor_framing()
	return true

func _current_lane() -> String:
	if not is_instance_valid(_actor): return ""
	for lane in _layout.get("lanes", []):
		if absf(float(lane.z_m) - _actor.position.z) < 0.001: return str(lane.id)
	return "default"

func _valid_actor_plane(z: float) -> bool:
	if absf(z - float(_layout.actor.get("z_m", 0.04))) < 0.001: return true
	for lane in _layout.get("lanes", []):
		if absf(z - float(lane.z_m)) < 0.001: return true
	return false

func _anchor_available(anchor: Dictionary) -> bool:
	return not anchor.has("source_lane") or str(anchor.source_lane) == _current_lane()

func _request_lane_link(anchor: Dictionary) -> Dictionary:
	for lane in _layout.get("lanes", []):
		if lane.id != anchor.target_lane: continue
		var point := pixel_to_art(_v2(anchor.target_foot_px), float(lane.z_m))
		var crouch: bool = bool(anchor.get("target_crouch", _actor.get("crouching")))
		if not _actor.call("can_place_at", point, crouch):
			return {"ok": false, "reason": "Authored lane arrival overlaps collision geometry."}
		_actor.call("restore_fixture_pose", point, float(_actor.get("facing")), crouch)
		_initialize_actor_framing()
		return {"ok": true, "kind": "authored_lane_handoff", "lane": lane.id, "claim": "Explicit fixture route connection; not recovered three-dimensional geometry."}
	return {"ok": false, "reason": "Unknown target traversal lane."}

func set_enabled_input(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		_jump_latch = false

func set_diagnostics_visible(enabled: bool) -> void:
	_debug_visible = enabled
	if is_instance_valid(_diagnostics):
		_diagnostics.visible = enabled

func set_camera_follow(enabled: bool) -> void:
	_camera_follow = enabled

func set_fixture_controls(axis: Vector2, crouch: bool = false, jump: bool = false) -> void:
	## Deterministic test/accessible UI input, still routed through the same actor solver.
	_manual_controls = {"axis": axis, "crouch": crouch}
	_jump_latch = _jump_latch or jump

func clear_fixture_controls() -> void:
	_manual_controls.clear()

func set_environment_lights_enabled(enabled: bool) -> void:
	for lamp in _light_nodes:
		lamp.visible = enabled

func get_diagnostics() -> Dictionary:
	return {
		"environment_id": _layout.get("environment_id", ""),
		"authority": "laboratory_fixture" if _fixture_authority else "external_snapshot",
		"surfaces": _layout.get("surfaces", []).size(),
		"obstacles": _layout.get("obstacles", []).size(),
		"anchors": _anchor_records.size(), "ladders": _layout.get("ladders", []).size(),
		"volumes": _layout.get("volumes", []).size(), "local_lights": _light_nodes.size(),
		"authored_fx_regions": _layout.get("fx_regions", []).size(),
		"generation": _generation, "diagnostics_visible": _debug_visible,
		"input_enabled": _input_enabled, "camera_policy": _camera_policy.duplicate(true),
		"external_binding": _external_binding.duplicate(true),
		"geometry_truth": _layout.get("calibration", {}).get("truth", "unavailable"),
		"actor": get_actor_pose()
	}

func set_lamp_enabled(enabled: bool) -> void:
	if is_instance_valid(_actor):
		_actor.call("set_lamp_enabled", enabled)

func get_effects_manifest() -> Dictionary:
	## Convert authoring pixels to the same canonical sector frame as the compositor.
	## The existing spatial_fx adapter owns rendering; no duplicate effect instance is created here.
	var regions: Array[Dictionary] = []
	var manifest: Dictionary = _renderer.call("get_manifest") if is_instance_valid(_renderer) else {}
	for region in manifest.get("fx_regions", []): regions.append(region.duplicate(true))
	for source in _layout.get("fx_regions", []):
		var region: Dictionary = source.duplicate(true)
		var position_art := pixel_to_art(_v2(source.position_px),float(source.z_m))
		var position_sector: Vector3 = _renderer.call("art_to_sector",position_art) if is_instance_valid(_renderer) else position_art
		region["position_m"] = [position_sector.x,position_sector.y,position_sector.z]
		region.erase("position_px")
		region.erase("z_m")
		if is_instance_valid(_renderer) and region.has("direction_xyz"):
			var direction: Array = region.direction_xyz
			var origin: Vector3 = _renderer.call("art_to_sector",Vector3.ZERO)
			var transformed: Vector3 = _renderer.call("art_to_sector",Vector3(direction[0],direction[1],direction[2]))
			transformed -= origin
			region.direction_xyz = [transformed.x,transformed.y,transformed.z]
		regions.append(region)
	return {"environment_id":_layout.get("environment_id",""),"fx_regions":regions}

func get_layout() -> Dictionary:
	return _layout.duplicate(true)

func get_actor_position_art() -> Vector3:
	return _actor.position if is_instance_valid(_actor) else Vector3.ZERO

func get_camera_policy(aspect: float = 16.0 / 9.0) -> Dictionary:
	return Guard.camera_policy(_layout, aspect) if not _layout.is_empty() else {"ok": false}

func _actor_camera_target() -> Vector2:
	if not is_instance_valid(_actor) or _camera_policy.is_empty(): return Vector2.ZERO
	var limits: Vector2 = _camera_policy.get("pan_limits_m", Vector2.ZERO)
	var target := Vector2(_actor.position.x * 0.36, (_actor.position.y + float(_actor.get("height_m")) * 0.5) * 0.22)
	return _keep_actor_inside(Vector2(clampf(target.x,-limits.x,limits.x),clampf(target.y,-limits.y,limits.y)))

func _keep_actor_inside(pan: Vector2) -> Vector2:
	if not is_instance_valid(_actor) or _camera_policy.is_empty(): return pan
	var limits: Vector2 = _camera_policy.get("pan_limits_m",Vector2.ZERO)
	var visible: Vector2 = _camera_policy.get("visible_extent_m",Vector2.ONE)
	var half_width := float(_actor.get("standing_height_m")) * 0.28 + 0.03
	var current_height := float(_actor.get("height_m"))
	var low := Vector2(_actor.position.x-half_width,_actor.position.y-0.06)
	var high := Vector2(_actor.position.x+half_width,_actor.position.y+current_height+0.06)
	# AABB fit constraints are continuous and clamped to the source-image exposure budget.
	pan.x = clampf(pan.x, high.x-visible.x*0.5, low.x+visible.x*0.5)
	pan.y = clampf(pan.y, high.y-visible.y*0.5, low.y+visible.y*0.5)
	return Vector2(clampf(pan.x,-limits.x,limits.x),clampf(pan.y,-limits.y,limits.y))

func _initialize_actor_framing() -> void:
	if not is_instance_valid(_renderer) or _camera_policy.is_empty(): return
	_camera_pan = _actor_camera_target()
	_renderer.call("set_camera_pan",_camera_pan)

func get_actor_framing() -> Dictionary:
	if not is_instance_valid(_actor) or _camera_policy.is_empty(): return {"ok":false}
	var bounds: AABB = _actor.call("get_visual_bounds_art")
	var visible: Vector2 = _camera_policy.get("visible_extent_m",Vector2.ONE)
	var current_pan: Vector2 = _renderer.call("get_camera_pan") if is_instance_valid(_renderer) else _camera_pan
	var viewport_min := current_pan-visible*0.5
	var viewport_max := current_pan+visible*0.5
	var low := Vector2(bounds.position.x,bounds.position.y)
	var high := Vector2(bounds.end.x,bounds.end.y)
	return {"ok":true,"actor_min_art_m":low,"actor_max_art_m":high,"viewport_min_art_m":viewport_min,"viewport_max_art_m":viewport_max,"camera_pan_m":current_pan,"fully_inside":low.x>=viewport_min.x-0.001 and low.y>=viewport_min.y-0.001 and high.x<=viewport_max.x+0.001 and high.y<=viewport_max.y+0.001,"source_safe_inset_m":_camera_policy.get("safe_inset_m",Vector2.ZERO)}

func _refresh_camera_policy() -> void:
	if _layout.is_empty():
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	_camera_policy = Guard.camera_policy(_layout, aspect)
	_camera_policy["aspect"] = aspect
	if is_instance_valid(_renderer) and _camera_policy.ok:
		_renderer.call("set_camera_zoom", float(_camera_policy.zoom))

func _nearby_ladder() -> Dictionary:
	if not is_instance_valid(_actor):
		return {}
	for ladder in _layout.get("ladders", []):
		var bottom := pixel_to_art(_v2(ladder.bottom_px), _actor.position.z)
		var top := pixel_to_art(_v2(ladder.top_px), _actor.position.z)
		if absf(_actor.position.x - bottom.x) <= float(ladder.get("reach_m", 0.32)) and _actor.position.y >= minf(bottom.y, top.y) - 0.2 and _actor.position.y <= maxf(bottom.y, top.y) + 0.2:
			return {"bottom": bottom, "top": top, "id": ladder.id}
	return {}

func toggle_nearest_tether() -> Dictionary:
	if not is_instance_valid(_actor) or not _fixture_authority:
		return {"ok": false, "reason": "No active fixture."}
	if not _tether_anchor.is_empty():
		_actor.call("clear_tether")
		_tether_anchor = ""
		return {"ok": true, "attached": false}
	var best := ""
	var distance := INF
	for id in _anchor_records:
		var anchor: Dictionary = _anchor_records[id]
		if anchor.kind != "tether":
			continue
		var candidate: float = _actor.position.distance_to(_anchor_positions[id])
		if candidate < distance and candidate <= float(anchor.get("reach_m", 1.2)):
			best = id
			distance = candidate
	if best.is_empty():
		return {"ok": false, "reason": "No reachable tether anchor."}
	_tether_anchor = best
	_actor.call("set_tether", _anchor_positions[best], float(_anchor_records[best].get("length_m", 3.0)))
	return {"ok": true, "attached": true, "anchor_id": best, "claim": "kinematic distance fixture; no rope forces"}

func pixel_to_art(point: Vector2, z_m: float = 0.04) -> Vector3:
	return Guard.pixel_to_art(_layout, point, z_m)

func art_to_pixel(point: Vector3) -> Vector2:
	return Guard.art_to_pixel(_layout, point)

static func _v2(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))

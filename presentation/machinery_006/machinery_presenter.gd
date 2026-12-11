extends Node3D
## Registered pre-rendered mechanisms. All transforms are visual representations
## of completed input. No collision bodies, infrastructure solver or input authority.

signal command_requested(request: Dictionary)
signal command_completed(receipt: Dictionary)
signal snapshot_presented(machine_id: String, snapshot: Dictionary)
signal load_rejected(errors: Array)

const StateGate = preload("res://presentation/machinery_006/machinery_state_gate.gd")
const Materials = preload("res://presentation/layered/layer_material.gd")
const BLEND: Shader = preload("res://presentation/machinery_006/shaders/state_blend.gdshader")
const CUTOUT: Shader = preload("res://presentation/machinery_006/shaders/state_cutout.gdshader")
const PLANAR_SHADOW: Shader = preload("res://presentation/machinery_006/shaders/planar_shadow.gdshader")
const MAX_TEXTURE_BYTES: int = 512 * 1024 * 1024
const MOTIONS := ["static", "rotation", "translation", "pose", "colour", "link"]

var automatic_interpolation: bool = true
var interpolation_period_s: float = 1.0 / 60.0
var _gate := StateGate.new()
var _package: Dictionary = {}
var _environment: Dictionary = {}
var _stage: Node3D
var _records: Array[Dictionary] = []
var _machines: Dictionary = {}
var _textures: Dictionary = {}
var _texture_bytes: int = 0
var _pan := Vector2.ZERO
var _previous: Dictionary = {}
var _current: Dictionary = {}
var _elapsed: Dictionary = {}
var _debug_view: String = "lit"
var _effects_enabled: bool = true
var _generation: int = 0
var _diagnostics_visible: bool = false
var _diagnostic_mesh: MeshInstance3D
var _diagnostic_labels: Dictionary = {}

func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _process(delta: float) -> void:
	if automatic_interpolation:
		advance_presentation(delta)

func load_package(source: Variant, environment_manifest: Dictionary) -> Dictionary:
	var candidate: Variant = source
	if source is String:
		if not str(source).begins_with("res://") or not str(source).ends_with(".json") or str(source).contains(".."):
			return _reject_load(["Machinery package must be a project-relative JSON file."])
		if not FileAccess.file_exists(source) or FileAccess.get_file_as_bytes(source).size() > 1024 * 1024:
			return _reject_load(["Machinery package is unavailable or exceeds 1 MiB."])
		candidate = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not candidate is Dictionary:
		return _reject_load(["Machinery package must be a JSON object."])
	var errors: Array[String] = validate_package(candidate, environment_manifest)
	if not errors.is_empty():
		return _reject_load(errors)
	var staged_textures: Dictionary = {}
	var texture_bytes: int = 0
	for path: String in texture_paths(candidate):
		if not ResourceLoader.exists(path):
			errors.append("Missing imported machinery texture: " + path)
			continue
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture == null or texture.get_width() < 1 or texture.get_height() < 1 or texture.get_width() > 8192 or texture.get_height() > 8192:
			errors.append("Invalid machinery Texture2D: " + path)
			continue
		texture_bytes += texture.get_width() * texture.get_height() * 4
		if texture_bytes > MAX_TEXTURE_BYTES:
			errors.append("Machinery decoded texture estimate exceeds 512 MiB.")
			break
		staged_textures[path] = texture
	if not errors.is_empty():
		return _reject_load(errors)
	for machine: Dictionary in candidate.mechanisms:
		for component: Dictionary in machine.components:
			var dimensions: Array = component.dimensions_px
			for path: String in _component_paths(component):
				var texture: Texture2D = staged_textures[path]
				if texture.get_width() != int(dimensions[0]) or texture.get_height() != int(dimensions[1]):
					errors.append("Declared machinery dimensions disagree with " + path)
			if component.motion == "colour":
				var alpha_check: Dictionary = same_coverage(staged_textures[component.albedo], staged_textures[component.alternate_albedo])
				if not alpha_check.ok:
					errors.append("Material endpoints require an identical coverage mask: %s (%s)." % [component.id, alpha_check.reason])
	if not errors.is_empty():
		return _reject_load(errors)
	var gate := StateGate.new()
	for machine: Dictionary in candidate.mechanisms:
		var binding: Dictionary = machine.binding
		var bound: Dictionary = gate.bind_source(machine.id, binding.entity_id, binding.sector_id, binding.source_kind, machine.commands, int(binding.get("minimum_generation", 0)))
		if not bound.ok:
			errors.append(bound.reason)
	if not errors.is_empty():
		return _reject_load(errors)
	var camera_data: Dictionary = environment_manifest.get("camera", {})
	var position_m: Vector3 = _v3(camera_data.get("position_m", [0, 0, 32]))
	var target_m: Vector3 = _v3(camera_data.get("target_m", [0, 0, 0]))
	var camera_basis: Basis = Basis.looking_at(target_m - position_m, _v3(camera_data.get("up_xyz", [0, 1, 0])))
	var reference_distance: float = position_m.distance_to(target_m)
	var stage := Node3D.new()
	stage.name = "RegisteredMachinery"
	stage.transform = Transform3D(camera_basis, target_m)
	var records: Array[Dictionary] = []
	var machines: Dictionary = {}
	for mechanism: Dictionary in candidate.mechanisms:
		var nodes: Array[Dictionary] = []
		var component_by_id: Dictionary = {}
		for component: Dictionary in mechanism.components:
			var depth: float = float(component.get("depth_m", 0.0))
			var projection_scale: float = (reference_distance + depth) / reference_distance if environment_manifest.projection == "perspective" else 1.0
			var extent: Array = component.get("extent_m", environment_manifest.extent_m)
			var size_m := Vector2(float(extent[0]), float(extent[1])) * projection_scale
			var dimensions: Array = component.dimensions_px
			var p: Array = component.get("pivot_px", [float(dimensions[0]) * 0.5, float(dimensions[1]) * 0.5])
			var pivot_m := Vector2((float(p[0]) / float(dimensions[0]) - 0.5) * size_m.x, (0.5 - float(p[1]) / float(dimensions[1])) * size_m.y)
			var offset: Array = component.get("offset_m", [0.0, 0.0])
			var pivot := Node3D.new()
			pivot.name = str(mechanism.id + "_" + component.id).validate_node_name()
			var base := Vector3(pivot_m.x + float(offset[0]) * projection_scale, pivot_m.y + float(offset[1]) * projection_scale, -depth)
			pivot.position = base
			var carrier := MeshInstance3D.new()
			carrier.name = "RegisteredCarrier"
			var mesh := QuadMesh.new()
			mesh.size = size_m
			carrier.mesh = mesh
			carrier.position = Vector3(-pivot_m.x, -pivot_m.y, 0)
			carrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			carrier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			var layer: Dictionary = component.duplicate(true)
			layer["surface_kind"] = component.get("surface_kind", "baked_lit_color")
			layer["baked_preserve"] = component.get("baked_preserve", 0.85)
			layer["relight_strength"] = component.get("relight_strength", 0.2)
			var material: ShaderMaterial = Materials.create(layer, staged_textures)
			material.shader = BLEND if component.alpha_mode == "blend" else CUTOUT
			if component.motion == "colour":
				material.set_shader_parameter("has_alternate", true)
				material.set_shader_parameter("alternate_texture", staged_textures[component.alternate_albedo])
			carrier.material_override = material
			pivot.add_child(carrier)
			var parent_id: String = str(component.get("parent_component", ""))
			var local_base: Vector3 = base
			if not parent_id.is_empty():
				var parent_record: Dictionary = component_by_id[parent_id]
				local_base -= Vector3(parent_record.rest_art)
				pivot.position = local_base
				parent_record.pivot.add_child(pivot)
			else:
				stage.add_child(pivot)
			pivot.visible = false
			var record: Dictionary = {"machine_id": mechanism.id, "source": component.duplicate(true),
				"pivot": pivot, "carrier": carrier, "material": material,
				"base": local_base, "rest_art": base, "parent_id": parent_id,
				"projection_scale": projection_scale, "texture_path": component.albedo,
				"shown_state": {}, "pivot_px": p.duplicate(), "size_m": size_m}
			if mechanism.has("cast_shadow_proxy") and not bool(component.get("exclude_shadow_proxy", false)):
				var shadow := MeshInstance3D.new()
				shadow.name = (str(mechanism.id) + "_" + str(component.id) + "_planar_shadow").validate_node_name()
				shadow.mesh = mesh
				shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var shadow_material := ShaderMaterial.new()
				shadow_material.shader = PLANAR_SHADOW
				shadow_material.set_shader_parameter("coverage_texture", staged_textures[component.albedo])
				shadow_material.set_shader_parameter("opacity", float(mechanism.cast_shadow_proxy.opacity))
				shadow.material_override = shadow_material
				shadow.visible = false
				stage.add_child(shadow)
				record["shadow"] = shadow
				record["shadow_material"] = shadow_material
			records.append(record)
			nodes.append(record)
			component_by_id[component.id] = record
		var lights: Array[Dictionary] = []
		for light_data: Dictionary in mechanism.get("lights", []):
			var light := OmniLight3D.new()
			light.name = (str(mechanism.id) + "_state_light").validate_node_name()
			light.position = _v3(light_data.position_m)
			light.light_color = Color(float(light_data.color_rgb[0]), float(light_data.color_rgb[1]), float(light_data.color_rgb[2]))
			light.omni_range = float(light_data.range_m)
			light.light_energy = 0.0
			light.shadow_enabled = false
			stage.add_child(light)
			var light_record: Dictionary = {"node": light, "source": light_data.duplicate(true)}
			if bool(light_data.get("show_marker", false)):
				var marker := MeshInstance3D.new()
				var sphere := SphereMesh.new()
				sphere.radius = 0.12
				sphere.height = 0.24
				sphere.radial_segments = 12
				sphere.rings = 6
				marker.mesh = sphere
				marker.position = light.position
				marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var lamp := StandardMaterial3D.new()
				lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				lamp.albedo_color = Color(0.08, 0.1, 0.12)
				lamp.emission_enabled = true
				lamp.emission = light.light_color
				lamp.emission_energy_multiplier = 0.0
				marker.material_override = lamp
				stage.add_child(marker)
				light_record["marker"] = marker
				light_record["material"] = lamp
			lights.append(light_record)
		machines[mechanism.id] = {"source": mechanism.duplicate(true), "components": nodes, "lights": lights}
	_retire()
	_gate = gate
	_stage = stage
	_package = candidate.duplicate(true)
	_environment = environment_manifest.duplicate(true)
	_records = records
	_machines = machines
	_textures = staged_textures
	_texture_bytes = texture_bytes
	_pan = Vector2.ZERO
	_previous.clear()
	_current.clear()
	_elapsed.clear()
	_generation += 1
	add_child(_stage)
	set_diagnostics_visible(_diagnostics_visible)
	set_debug_view(_debug_view)
	return {"ok": true, "environment_id": _package.environment_id, "mechanisms": _machines.size(), "generation": _generation}

func bind_source(machine_id: String, entity_id: String, sector_id: String, source_kind: String, minimum_generation: int = 0) -> Dictionary:
	if not _machines.has(machine_id):
		return {"ok": false, "reason": "Unknown machinery ID."}
	var result: Dictionary = _gate.bind_source(machine_id, entity_id, sector_id, source_kind, _machines[machine_id].source.commands, minimum_generation)
	if result.ok:
		_previous.erase(machine_id)
		_current.erase(machine_id)
		_elapsed.erase(machine_id)
		_apply_machine(machine_id, {}, {})
	return result

func apply_snapshot(machine_id: String, envelope: Dictionary) -> Dictionary:
	if not _machines.has(machine_id):
		return {"ok": false, "reason": "Unknown machinery ID."}
	var state_error: String = StateGate.validate_snapshot(envelope)
	if not state_error.is_empty():
		return {"ok": false, "reason": state_error}
	for component: Dictionary in _machines[machine_id].components:
		var source: Dictionary = component.source
		if source.motion not in ["static", "link"]:
			var field: String = str(source.field)
			if not envelope.state.has(field):
				return {"ok": false, "reason": "Completed snapshot omits component field: " + field}
			if source.motion == "pose" and not source.states.has(str(envelope.state[field])):
				return {"ok": false, "reason": "Snapshot names an unauthored endpoint pose."}
			if source.motion in ["rotation", "translation", "colour"] and not StateGate.number(envelope.state[field]):
				return {"ok": false, "reason": "Transform/material component requires a numeric field."}
	var result: Dictionary = _gate.apply_snapshot(machine_id, envelope)
	if not result.ok:
		return result
	var snapshot: Dictionary = _gate.get_snapshot(machine_id)
	_previous[machine_id] = {} if result.discontinuity else _current.get(machine_id, {}).duplicate(true)
	_current[machine_id] = snapshot.state.duplicate(true)
	_elapsed[machine_id] = 0.0 if not _previous[machine_id].is_empty() else interpolation_period_s
	_apply_fraction(machine_id, 1.0 if _previous[machine_id].is_empty() else 0.0)
	snapshot_presented.emit(machine_id, snapshot)
	return result

func request_command(machine_id: String, command: String, value: Variant = null) -> Dictionary:
	var result: Dictionary = _gate.request_command(machine_id, command, value)
	if result.ok:
		command_requested.emit(result.request.duplicate(true))
	return result

func apply_receipt(machine_id: String, receipt: Dictionary) -> Dictionary:
	var result: Dictionary = _gate.apply_receipt(machine_id, receipt)
	if result.ok:
		command_completed.emit(result.duplicate(true))
	return result

func advance_presentation(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0 or not is_finite(interpolation_period_s) or interpolation_period_s <= 0.0:
		return
	for machine_id: String in _current:
		_elapsed[machine_id] = minf(float(_elapsed.get(machine_id, 0.0)) + delta, interpolation_period_s)
		_apply_fraction(machine_id, float(_elapsed[machine_id]) / interpolation_period_s)

func apply_interpolation(fraction: float) -> bool:
	if not is_finite(fraction):
		return false
	for machine_id: String in _current:
		_apply_fraction(machine_id, clampf(fraction, 0.0, 1.0))
	return true

func _apply_fraction(machine_id: String, fraction: float) -> void:
	var current: Dictionary = _current.get(machine_id, {})
	var previous: Dictionary = _previous.get(machine_id, {})
	var continuous: Dictionary = current.duplicate(true)
	# A finite pair of completed numeric values may interpolate; discrete state and
	# damage/power/pressure consequences remain on the latest completed snapshot.
	for field: String in ["position_fraction", "angle_rad", "frost_fraction"]:
		if current.has(field) and previous.has(field):
			continuous[field] = lerpf(float(previous[field]), float(current[field]), fraction)
	_apply_machine(machine_id, current, continuous)

func _apply_machine(machine_id: String, current: Dictionary, continuous: Dictionary) -> void:
	var has_snapshot: bool = not current.is_empty()
	var installed: bool = bool(current.get("installed", true))
	for record: Dictionary in _machines[machine_id].components:
		var source: Dictionary = record.source
		var shown: Dictionary = continuous if bool(source.get("interpolate", true)) else current
		record.pivot.visible = has_snapshot and installed
		if source.has("visible_when"):
			for field: String in source.visible_when:
				record.pivot.visible = record.pivot.visible and current.get(field, null) == source.visible_when[field]
		var scale_at_depth: float = record.projection_scale
		var parallax_offset: Vector2 = _pan * (1.0 - float(source.get("parallax", 1.0)) * scale_at_depth) if str(record.parent_id).is_empty() else Vector2.ZERO
		record.pivot.position = record.base + Vector3(parallax_offset.x, parallax_offset.y, 0)
		record.pivot.rotation = Vector3.ZERO
		var field: String = str(source.get("field", ""))
		if source.motion == "rotation":
			var amount: float = float(shown.get(field, 0.0))
			var rotation: float = amount if field == "angle_rad" else lerpf(float(source.rotation_rad[0]), float(source.rotation_rad[1]), amount)
			record.pivot.rotation.z = rotation
		elif source.motion == "translation":
			record.pivot.position += _v3(source.translation_m) * float(shown.get(field, 0.0)) * scale_at_depth
		elif source.motion == "pose":
			var pose: String = str(current.get(field, ""))
			if source.states.has(pose):
				record.texture_path = str(source.states[pose])
				record.material.set_shader_parameter("albedo_texture", _textures[record.texture_path])
		elif source.motion == "colour":
			record.material.set_shader_parameter("material_fraction", float(shown.get(field, 0.0)))
		record.material.set_shader_parameter("damage_fraction", float(current.get("damage_fraction", 0.0)) if source.get("show_damage", false) else 0.0)
		record.material.set_shader_parameter("emission_strength", float(source.get("emission_strength", 1.0)) * float(current.get("power_fraction", 1.0)))
		record.shown_state = shown.duplicate(true)
	# A telescoping display rod follows two already-presented attachment points.
	# Its original pixels stretch only along their authored axis. This is an
	# explicit 2.5D presentation constraint, never a recovered mechanical solver.
	for record: Dictionary in _machines[machine_id].components:
		var source: Dictionary = record.source
		if source.motion != "link":
			continue
		var start: Vector3 = _component_anchor(machine_id, source.link_from)
		var end: Vector3 = _component_anchor(machine_id, source.link_to)
		var reference_start: Vector2 = _image_point(record, source.pivot_px)
		var reference_end: Vector2 = _image_point(record, source.rest_to_px)
		var rest_vector: Vector2 = reference_end - reference_start
		var vector := Vector2(end.x - start.x, end.y - start.y)
		if vector.length() > 0.000001 and rest_vector.length() > 0.000001:
			var stretch: float = vector.length() / rest_vector.length()
			record.pivot.basis = Basis(Vector3.BACK, vector.angle()) * Basis.from_scale(Vector3(stretch, 1, 1)) * Basis(Vector3.BACK, -rest_vector.angle())
			record.pivot.position = start
	var shadow_settings: Dictionary = _machines[machine_id].source.get("cast_shadow_proxy", {})
	if not shadow_settings.is_empty():
		for record: Dictionary in _machines[machine_id].components:
			if not record.has("shadow"):
				continue
			var origin: Vector2 = _image_point(record, shadow_settings.origin_px)
			var shear: float = float(shadow_settings.height_shear)
			var flatten: float = float(shadow_settings.height_scale)
			var projection := Transform3D(Basis(Vector3(1, 0, 0), Vector3(shear, flatten, 0), Vector3(0, 0, 1)),
				Vector3(-shear * origin.y, (1.0 - flatten) * origin.y, -float(shadow_settings.depth_m)))
			var in_art: Transform3D = _stage.global_transform.affine_inverse() * record.carrier.global_transform
			record.shadow.transform = projection * in_art
			record.shadow.visible = record.pivot.is_visible_in_tree() and _effects_enabled and _debug_view == "lit"
			record.shadow_material.set_shader_parameter("coverage_texture", _textures[record.texture_path])
	for entry: Dictionary in _machines[machine_id].lights:
		var state_field: String = str(entry.source.get("field", "power_fraction"))
		entry.node.light_energy = float(entry.source.energy) * float(current.get(state_field, 0.0)) if has_snapshot and installed and _effects_enabled and _debug_view == "lit" else 0.0
		if entry.has("marker"):
			entry.marker.visible = has_snapshot and installed and _debug_view == "lit"
			# An unshaded laboratory status marker must change its actual surface
			# colour as well as emission. Emission alone is not visible in every
			# unshaded material path and previously left the receiver apparently off.
			var active_fraction: float = clampf(float(current.get(state_field, 0.0)), 0.0, 1.0) if has_snapshot and installed and _effects_enabled else 0.0
			entry.material.albedo_color = Color(0.08, 0.1, 0.12).lerp(entry.node.light_color, active_fraction)
			entry.material.emission_energy_multiplier = float(entry.node.light_energy) * 2.0
	if _diagnostics_visible:
		_refresh_diagnostics()

func _component_anchor(machine_id: String, anchor: Dictionary) -> Vector3:
	for record: Dictionary in _machines[machine_id].components:
		if str(record.source.id) == str(anchor.component):
			var absolute: Vector2 = _image_point(record, anchor.position_px)
			var pivot_point: Vector2 = _image_point(record, record.pivot_px)
			var local := Vector3(absolute.x - pivot_point.x, absolute.y - pivot_point.y, 0)
			return _stage.to_local(record.pivot.to_global(local))
	return Vector3.ZERO

static func _image_point(record: Dictionary, point: Array) -> Vector2:
	return Vector2((float(point[0]) / float(record.source.dimensions_px[0]) - 0.5) * record.size_m.x,
		(0.5 - float(point[1]) / float(record.source.dimensions_px[1])) * record.size_m.y)

func set_camera_pan(pan_m: Vector2) -> bool:
	if not is_finite(pan_m.x) or not is_finite(pan_m.y):
		return false
	_pan = pan_m
	for machine_id: String in _current:
		var fraction: float = clampf(float(_elapsed.get(machine_id, interpolation_period_s)) / maxf(interpolation_period_s, 0.000001), 0, 1)
		_apply_fraction(machine_id, fraction)
	return true

func set_debug_view(value: String) -> bool:
	if not Materials.DEBUG_VIEWS.has(value):
		return false
	_debug_view = value
	for record: Dictionary in _records:
		record.material.set_shader_parameter("debug_view", Materials.DEBUG_VIEWS[value])
	set_effects_enabled(_effects_enabled)
	_refresh_diagnostics()
	return true

func set_diagnostics_visible(value: bool) -> void:
	## Optional live authoring geometry, sharing the machinery art frame. The
	## graphic overlay carries no collision or mechanical authority.
	_diagnostics_visible = value
	if value and is_instance_valid(_stage) and not is_instance_valid(_diagnostic_mesh):
		_diagnostic_mesh = MeshInstance3D.new()
		_diagnostic_mesh.name = "MachineryPivotAndLinkDiagnostics"
		_diagnostic_mesh.mesh = ImmediateMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = true
		material.vertex_color_use_as_albedo = true
		material.render_priority = 127
		_diagnostic_mesh.material_override = material
		_diagnostic_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stage.add_child(_diagnostic_mesh)
		var pixel_size: float = float(_environment.extent_m[1]) / 1080.0 * 0.8
		for record: Dictionary in _records:
			var label := Label3D.new()
			label.text = str(record.source.id)
			label.font_size = 20
			label.pixel_size = pixel_size
			label.outline_size = 4
			label.no_depth_test = true
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.render_priority = 127
			label.modulate = Color(0.76, 0.95, 1.0)
			_stage.add_child(label)
			_diagnostic_labels[str(record.machine_id) + "/" + str(record.source.id)] = label
	_refresh_diagnostics()

func _refresh_diagnostics() -> void:
	if not is_instance_valid(_diagnostic_mesh):
		return
	var shown: bool = _diagnostics_visible and _debug_view == "lit"
	_diagnostic_mesh.visible = shown
	for label: Label3D in _diagnostic_labels.values():
		label.visible = shown
	if not shown:
		return
	var lines: ImmediateMesh = _diagnostic_mesh.mesh
	lines.clear_surfaces()
	if _records.is_empty():
		return
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var radius: float = float(_environment.extent_m[1]) * 0.006
	for record: Dictionary in _records:
		var origin: Vector3 = _stage.to_local(record.pivot.global_position)
		var color := Color(0.42, 0.91, 1.0) if record.source.motion == "rotation" else Color(1.0, 0.77, 0.32)
		_diagnostic_line(lines, origin - Vector3.RIGHT * radius, origin + Vector3.RIGHT * radius, color)
		_diagnostic_line(lines, origin - Vector3.UP * radius, origin + Vector3.UP * radius, color)
		var label: Label3D = _diagnostic_labels[str(record.machine_id) + "/" + str(record.source.id)]
		label.position = origin + Vector3(radius * 0.8, radius * 1.6, 0.1)
		if not str(record.parent_id).is_empty():
			var parent_origin: Vector3 = _stage.to_local(record.pivot.get_parent().global_position)
			_diagnostic_line(lines, parent_origin, origin, Color(0.32, 0.7, 0.82))
		if record.source.motion == "link":
			var start: Vector3 = _component_anchor(record.machine_id, record.source.link_from)
			var end: Vector3 = _component_anchor(record.machine_id, record.source.link_to)
			_diagnostic_line(lines, start, end, Color(1.0, 0.4, 0.85))
		elif record.source.motion == "translation":
			var destination: Vector3 = record.base + _v3(record.source.translation_m) * record.projection_scale
			_diagnostic_line(lines, record.base, destination, Color(0.5, 1.0, 0.55))
	lines.surface_end()

static func _diagnostic_line(lines: ImmediateMesh, start: Vector3, end: Vector3, color: Color) -> void:
	lines.surface_set_color(color)
	lines.surface_add_vertex(start)
	lines.surface_set_color(color)
	lines.surface_add_vertex(end)

func set_effects_enabled(value: bool) -> void:
	_effects_enabled = value
	for machine_id: String in _current:
		_apply_fraction(machine_id, clampf(float(_elapsed.get(machine_id, interpolation_period_s)) / maxf(interpolation_period_s, 0.000001), 0, 1))

func get_snapshot(machine_id: String) -> Dictionary:
	return _gate.get_snapshot(machine_id)

func get_package() -> Dictionary:
	return _package.duplicate(true)

func get_registered_point(machine_id: String, component_id: String, image_point_px: Array) -> Dictionary:
	## Authoring diagnostic of the actual current carrier transform. Coordinates are
	## authored art-plane metres, never measured metric reconstruction of image art.
	if not _machines.has(machine_id) or not _vector(image_point_px, 2, 8192):
		return {"ok": false, "reason": "Unknown mechanism or invalid image point."}
	for record: Dictionary in _machines[machine_id].components:
		if record.source.id == component_id:
			var position_m: Vector3 = _component_anchor(machine_id, {"component": component_id, "position_px": image_point_px})
			return {"ok": true, "art_position_m": [position_m.x, position_m.y, position_m.z], "calibration": "authored art plane"}
	return {"ok": false, "reason": "Unknown machinery component."}

func get_diagnostics() -> Dictionary:
	var components: Array[Dictionary] = []
	var state_lights: Array[Dictionary] = []
	for record: Dictionary in _records:
		var origin: Vector3 = _stage.to_local(record.pivot.global_position)
		components.append({"machine_id": record.machine_id, "component_id": record.source.id,
			"motion": record.source.motion, "pivot_px": record.pivot_px.duplicate(),
			"parent_component": record.parent_id,
			"pivot_art_m": [origin.x, origin.y, origin.z], "rotation_rad": record.pivot.rotation.z,
			"visible": record.pivot.visible, "texture": record.texture_path,
			"alpha_mode": record.source.alpha_mode, "shown_state": record.shown_state.duplicate(true),
			"coverage_policy": "single common alpha" if record.source.motion == "colour" else "authored RGBA",
			"registration": record.source.get("registration", "author-supplied; unqualified"),
			"kinematics": "discrete authored endpoint" if record.source.motion == "pose" else "presentation transform"})
	for machine_id: String in _machines:
		for entry: Dictionary in _machines[machine_id].lights:
			state_lights.append({"machine_id": machine_id, "field": entry.source.get("field", "power_fraction"),
				"energy": entry.node.light_energy, "position_m": entry.source.position_m.duplicate(),
				"marker": entry.has("marker"), "classification": "state-driven presentation light; not radiometric evidence"})
	var result: Dictionary = _gate.get_statistics()
	result.merge({"environment_id": _package.get("environment_id", ""), "package_generation": _generation,
		"components": components, "state_lights": state_lights, "unique_textures": _textures.size(), "logical_rgba8_texture_bytes": _texture_bytes,
		"full_resolution_viewports": 0, "debug_view": _debug_view, "pivot_overlay": _diagnostics_visible,
		"optical_claim": "digital alpha coverage; no measured refraction or optical transmission"})
	return result

func clear_package() -> void:
	_retire()
	_gate = StateGate.new()
	_package.clear()
	_environment.clear()
	_previous.clear()
	_current.clear()
	_elapsed.clear()
	_generation += 1

func _retire() -> void:
	if is_instance_valid(_stage):
		_stage.visible = false
		if _stage.get_parent() == self:
			remove_child(_stage)
		_stage.queue_free()
	_stage = null
	_diagnostic_mesh = null
	_diagnostic_labels.clear()
	_records.clear()
	_machines.clear()
	_textures.clear()
	_texture_bytes = 0

func _reject_load(errors: Array) -> Dictionary:
	load_rejected.emit(errors.duplicate())
	return {"ok": false, "errors": errors}

static func same_coverage(left: Texture2D, right: Texture2D) -> Dictionary:
	if left.get_size() != right.get_size():
		return {"ok": false, "reason": "endpoint dimensions differ"}
	var a: Image = left.get_image()
	var b: Image = right.get_image()
	if a == null or b == null:
		return {"ok": false, "reason": "coverage is unreadable"}
	if a.is_compressed():
		a.decompress()
	if b.is_compressed():
		b.decompress()
	a.convert(Image.FORMAT_RGBA8)
	b.convert(Image.FORMAT_RGBA8)
	var aa: PackedByteArray = a.get_data()
	var bb: PackedByteArray = b.get_data()
	var bytes: int = a.get_width() * a.get_height() * 4
	for i in range(3, bytes, 4):
		if aa[i] != bb[i]:
			return {"ok": false, "reason": "decoded alpha differs at pixel %d" % (i / 4)}
	return {"ok": true, "pixels_checked": bytes / 4, "reason": ""}

static func validate_package(package: Dictionary, environment: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if package.get("schema_version", null) != 1 or not package.get("environment_id", null) is String or package.get("environment_id") != environment.get("environment_id"):
		errors.append("Machinery schema/version and environment binding must match the loaded environment.")
	if environment.get("projection", "") not in ["side", "oblique", "perspective"]:
		errors.append("Machinery requires a documented environment projection.")
	if not _vector(environment.get("extent_m", []), 2, 100000.0) or float(environment.extent_m[0]) <= 0 or float(environment.extent_m[1]) <= 0:
		errors.append("Environment extent must be finite and positive.")
	var camera: Variant = environment.get("camera", {})
	if not camera is Dictionary:
		errors.append("Environment camera must be an object.")
	else:
		for key in ["position_m", "target_m", "up_xyz"]:
			if camera.has(key) and not _vector(camera[key], 3, 100000.0):
				errors.append("Invalid environment camera " + key)
		if errors.is_empty():
			var forward: Vector3 = _v3(camera.get("target_m", [0, 0, 0])) - _v3(camera.get("position_m", [0, 0, 32]))
			var up: Vector3 = _v3(camera.get("up_xyz", [0, 1, 0]))
			if forward.length() < 0.01 or up.length() < 0.01 or forward.normalized().cross(up.normalized()).length() < 0.001:
				errors.append("Environment camera basis is degenerate.")
	var mechanisms: Variant = package.get("mechanisms", null)
	if not mechanisms is Array or mechanisms.is_empty() or mechanisms.size() > 64:
		errors.append("A package requires 1..64 mechanisms.")
		return errors
	var ids: Dictionary = {}
	var total_components: int = 0
	for machine: Variant in mechanisms:
		if not machine is Dictionary or not machine.get("id", null) is String or not StateGate.valid_id(machine.id) or ids.has(machine.id):
			errors.append("Mechanism IDs must be nonempty and unique.")
			continue
		ids[machine.id] = true
		var binding: Variant = machine.get("binding", null)
		var commands: Variant = machine.get("commands", null)
		if not binding is Dictionary or not commands is Array:
			errors.append("Mechanism requires explicit binding and commands.")
		else:
			for key in ["entity_id", "sector_id"]:
				if not binding.get(key, null) is String or not StateGate.valid_id(binding[key]):
					errors.append("Invalid mechanism binding " + key)
			if binding.get("source_kind", "") not in StateGate.SOURCE_KINDS or not StateGate.counter(binding.get("minimum_generation", 0)):
				errors.append("Invalid mechanism source kind or generation floor.")
		var components: Variant = machine.get("components", null)
		if not components is Array or components.is_empty() or components.size() > 32:
			errors.append("Each mechanism requires 1..32 components.")
			continue
		total_components += components.size()
		var component_ids: Dictionary = {}
		for component: Variant in components:
			if not component is Dictionary or not component.get("id", null) is String or not StateGate.valid_id(component.id) or component_ids.has(component.id):
				errors.append("Component IDs must be nonempty and unique per mechanism.")
				continue
			if component.has("parent_component"):
				var parent_id: Variant = component.parent_component
				if not parent_id is String or not component_ids.has(parent_id):
					errors.append("Component parent must precede its child; cyclic or missing linkage is invalid.")
				else:
					var parent: Dictionary = component_ids[parent_id]
					for key in ["depth_m", "parallax", "extent_m", "dimensions_px", "offset_m"]:
						if component.get(key, null) != parent.get(key, null):
							errors.append("Articulated components must share the same reference framing: " + key)
			component_ids[component.id] = component
			if component.get("motion", "") not in MOTIONS or component.get("alpha_mode", "") not in ["blend", "cutout"]:
				errors.append("Component requires an explicit motion and alpha mode.")
			if not _vector(component.get("dimensions_px", []), 2, 8192.0) or float(component.dimensions_px[0]) < 1 or float(component.dimensions_px[1]) < 1:
				errors.append("Component requires image dimensions in 1..8192.")
			elif not StateGate.counter(component.dimensions_px[0]) or not StateGate.counter(component.dimensions_px[1]):
				errors.append("Image dimensions must be integral pixels.")
			for key in ["depth_m", "parallax", "baked_preserve", "relight_strength", "emission_strength", "alpha_cutoff"]:
				if component.has(key) and (not StateGate.number(component[key]) or absf(float(component[key])) > 1000.0):
					errors.append("Invalid component scalar: " + key)
			for key in ["lit", "show_damage", "interpolate", "exclude_shadow_proxy"]:
				if component.has(key) and not component[key] is bool:
					errors.append("Component option requires an explicit boolean: " + key)
			for key in ["parallax", "baked_preserve", "relight_strength", "emission_strength", "alpha_cutoff"]:
				if component.has(key) and StateGate.number(component[key]) and float(component[key]) < 0:
					errors.append("Component display response cannot be negative: " + key)
			for key in ["baked_preserve", "alpha_cutoff"]:
				if component.has(key) and StateGate.number(component[key]) and float(component[key]) > 1:
					errors.append("Component fraction must be in [0, 1]: " + key)
			for key in ["extent_m", "pivot_px", "offset_m", "rotation_rad"]:
				if component.has(key) and not _vector(component[key], 2, 100000.0):
					errors.append("Invalid component vector: " + key)
			if component.has("extent_m") and _vector(component.extent_m, 2, 100000.0) and (float(component.extent_m[0]) <= 0 or float(component.extent_m[1]) <= 0):
				errors.append("Component extent must be positive.")
			if component.get("motion", "static") not in ["static", "link"]:
				var field: Variant = component.get("field", null)
				if not field is String or (not StateGate.NUMERIC_FIELDS.has(field) and not StateGate.ENUM_FIELDS.has(field) and field != "pose"):
					errors.append("Component must declare a documented state field.")
				if component.get("motion", "") in ["translation", "colour"] and field not in ["position_fraction", "frost_fraction"]:
					errors.append("Translation and colour transitions require a bounded authored fraction.")
				if component.get("motion", "") == "rotation" and field not in ["position_fraction", "angle_rad"]:
					errors.append("Rotation must use radians or normalized mechanical position.")
			if component.get("motion", "") == "rotation" and component.get("field", "") != "angle_rad" and not _vector(component.get("rotation_rad", []), 2, TAU * 16):
				errors.append("Fraction-driven rotation requires two finite angles in radians.")
			if component.get("motion", "") == "translation" and not _vector(component.get("translation_m", []), 3, 10000.0):
				errors.append("Translation requires a finite displacement in metres.")
			if component.get("motion", "") == "link":
				if component.has("parent_component") or not _vector(component.get("rest_to_px", []), 2, 8192) or not _vector(component.get("pivot_px", []), 2, 8192):
					errors.append("A linkage requires explicit reference endpoints and no transform parent.")
				for key in ["link_from", "link_to"]:
					var anchor: Variant = component.get(key, null)
					if not anchor is Dictionary or not _vector(anchor.get("position_px", []), 2, 8192) or not anchor.get("component", null) is String or not component_ids.has(anchor.component) or anchor.component == component.id:
						errors.append("Linkage anchors must reference earlier rigid components with image coordinates.")
					elif component_ids[anchor.component].get("motion", "") == "link":
						errors.append("A display linkage cannot depend on another stretch linkage.")
			if component.get("motion", "") == "pose":
				var states: Variant = component.get("states", null)
				if not states is Dictionary or states.is_empty() or states.size() > 16:
					errors.append("Pose component requires 1..16 authored states.")
			if component.get("motion", "") == "colour" and not _texture_path(component.get("alternate_albedo", null)):
				errors.append("Colour transition requires an alternate albedo with common coverage.")
			if component.has("visible_when") and not component.visible_when is Dictionary:
				errors.append("visible_when must contain documented state comparisons.")
			if component.has("maps"):
				if not component.maps is Dictionary:
					errors.append("Component maps must be an object.")
				else:
					for key: Variant in component.maps:
						if key not in ["normal", "emissive", "roughness", "ao", "material"]:
							errors.append("Machinery does not infer metric depth or accept unknown maps.")
			if not _texture_path(component.get("albedo", null)):
				errors.append("Component albedo must be a project texture path.")
			for path: Variant in _component_paths(component):
				if not _texture_path(path):
					errors.append("Invalid or executable component texture path.")
		var lights: Variant = machine.get("lights", [])
		if machine.has("cast_shadow_proxy"):
			var shadow: Variant = machine.cast_shadow_proxy
			if not shadow is Dictionary or not _vector(shadow.get("origin_px", []), 2, 8192):
				errors.append("Planar shadow proxy requires an explicit image-space ground origin.")
			else:
				for key in ["height_shear", "height_scale", "opacity", "depth_m"]:
					if not StateGate.number(shadow.get(key)) or absf(float(shadow[key])) > 10:
						errors.append("Planar shadow proxy values must be finite and bounded.")
				if StateGate.number(shadow.get("opacity")) and (float(shadow.opacity) < 0 or float(shadow.opacity) > 1):
					errors.append("Planar shadow opacity must be in [0, 1].")
		if not lights is Array or lights.size() > 4:
			errors.append("Mechanism allows at most four explicitly bound visual lights.")
		else:
			for light: Variant in lights:
				if not light is Dictionary or not _vector(light.get("position_m", []), 3, 100000.0) or not _vector(light.get("color_rgb", []), 3, 1.0):
					errors.append("Light needs a finite art-frame position and RGB colour.")
					continue
				for key in ["energy", "range_m"]:
					if not StateGate.number(light.get(key)) or float(light[key]) < 0 or float(light[key]) > 100.0:
						errors.append("Light energy/range must be finite in 0..100.")
				if light.get("field", "power_fraction") not in ["power_fraction", "illumination_fraction"]:
					errors.append("Visual light must be bound to power or illumination fraction.")
	if total_components > 128:
		errors.append("Package exceeds 128 visual components.")
	return errors

static func texture_paths(package: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for machine: Dictionary in package.get("mechanisms", []):
		for component: Dictionary in machine.get("components", []):
			for path: String in _component_paths(component):
				if path not in result:
					result.append(path)
	return result

static func _component_paths(component: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	for key in ["albedo", "alternate_albedo"]:
		if component.has(key):
			paths.append(str(component[key]))
	for key in ["states", "maps"]:
		if component.get(key, null) is Dictionary:
			for path: Variant in component[key].values():
				paths.append(str(path))
	return paths

static func _texture_path(value: Variant) -> bool:
	return value is String and str(value).begins_with("res://") and not str(value).contains("..") and str(value).get_extension().to_lower() in ["png", "webp", "svg", "exr"]

static func _vector(value: Variant, length: int, bound: float) -> bool:
	if not value is Array or value.size() != length:
		return false
	for item: Variant in value:
		if not StateGate.number(item) or absf(float(item)) > bound:
			return false
	return true

static func _v3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

@tool
extends Node3D
## Pre-rendered artwork at real spatial depths. Presentation only; never physics authority.
## Load is transactional: an invalid/missing pack leaves the currently visible environment intact.

signal environment_loaded(environment_id: String)
signal environment_cleared
signal load_rejected(errors: Array)
signal diagnostics_changed

const Guard = preload("res://presentation/layered/manifest_guard.gd")
const Materials = preload("res://presentation/layered/layer_material.gd")
const QUALITY_SUBDIVISIONS := {"full": 64, "balanced": 32, "performance": 12}
const MAX_TEXTURE_BYTES: int = 1536 * 1024 * 1024

var _manifest: Dictionary = {}
var _container: Node3D
var _art_root: Node3D
var _records: Array[Dictionary] = []
var _textures: Dictionary = {}
var _texture_bytes: int = 0
var _camera: Camera3D
var _camera_aspect: float = 16.0 / 9.0
var _camera_position := Vector3(0.0, 0.0, 32.0)
var _camera_target := Vector3.ZERO
var _art_basis := Basis.IDENTITY
var _reference_distance: float = 32.0
var _pan := Vector2.ZERO
var _zoom: float = 1.0
var _quality: String = "balanced"
var _debug_view: String = "lit"
var _normal_strength_multiplier: float = 1.0
var _emission_strength_multiplier: float = 1.0
var _relight_strength_multiplier: float = 1.0
var _depth_enabled: bool = false
var _last_load_us: int = 0
var _load_generation: int = 0

func load_manifest(source: Variant) -> Dictionary:
	var started := Time.get_ticks_usec()
	var parsed := Guard.parse_source(source)
	if not parsed.ok:
		load_rejected.emit(parsed.errors)
		return parsed
	var manifest: Dictionary = parsed.manifest
	var errors: Array[String] = []
	var staged_textures: Dictionary = {}
	var staged_bytes: int = 0
	for path in Guard.texture_paths(manifest):
		if not ResourceLoader.exists(path):
			errors.append("Texture is unavailable or not imported: %s." % path)
			continue
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
		if texture == null:
			errors.append("Resource is not a Texture2D: %s." % path)
			continue
		if texture.get_width() < 1 or texture.get_height() < 1 or texture.get_width() > Guard.MAX_TEXTURE_DIMENSION or texture.get_height() > Guard.MAX_TEXTURE_DIMENSION:
			errors.append("Texture dimensions outside 1..8192 pixels: %s." % path)
			continue
		staged_bytes += texture.get_width() * texture.get_height() * 4
		if staged_bytes > MAX_TEXTURE_BYTES:
			errors.append("Decoded texture estimate exceeds 1536 MiB; split the environment into streaming sectors.")
			break
		staged_textures[path] = texture
	for layer in manifest.layers:
		if not staged_textures.has(layer.albedo):
			continue
		var colour: Texture2D = staged_textures[layer.albedo]
		var dimensions := Vector2i(colour.get_width(), colour.get_height())
		if layer.has("dimensions_px") and dimensions != Vector2i(int(layer.dimensions_px[0]), int(layer.dimensions_px[1])):
			errors.append("%s declares dimensions %s but its albedo is %s." % [layer.id, layer.dimensions_px, dimensions])
		for channel in layer.get("maps", {}):
			var path: String = layer.maps[channel]
			if staged_textures.has(path):
				var auxiliary: Texture2D = staged_textures[path]
				if dimensions != Vector2i(auxiliary.get_width(), auxiliary.get_height()):
					errors.append("%s %s resolution does not match its colour artwork." % [layer.id, channel])
	if not errors.is_empty():
		load_rejected.emit(errors)
		return {"ok": false, "errors": errors, "warnings": parsed.warnings, "environment_id": manifest.environment_id}

	var camera_data: Dictionary = manifest.get("camera", {})
	var camera_position := _vec3(camera_data.get("position_m", [0.0, 0.0, 32.0]))
	var camera_target := _vec3(camera_data.get("target_m", [0.0, 0.0, 0.0]))
	var camera_up := _vec3(camera_data.get("up_xyz", [0.0, 1.0, 0.0]))
	var art_basis := Basis.looking_at(camera_target - camera_position, camera_up)
	var reference_distance := camera_position.distance_to(camera_target)
	var stage := Node3D.new()
	stage.name = "LayeredEnvironment"
	var art_root := Node3D.new()
	art_root.name = "AuthoredCameraFrame"
	art_root.transform = Transform3D(art_basis, camera_target)
	stage.add_child(art_root)
	var ordered: Array[Dictionary] = []
	for layer in manifest.layers:
		ordered.append(layer.duplicate(true))
	ordered.sort_custom(_back_to_front)
	var ties := _tie_offsets(ordered)
	var staged_records: Array[Dictionary] = []
	for index in ordered.size():
		var layer: Dictionary = ordered[index]
		var perspective: bool = manifest.projection == "perspective"
		var plane_distance: float = reference_distance + float(layer.depth_m)
		var projection_scale: float = plane_distance / reference_distance if perspective else 1.0
		var extent: Array = layer.get("extent_m", manifest.extent_m)
		var mesh := QuadMesh.new()
		mesh.size = Vector2(float(extent[0]), float(extent[1])) * projection_scale
		var has_depth: bool = layer.get("maps", {}).has("depth")
		var subdivisions: int = _subdivisions_for(layer) if has_depth and _depth_enabled else 0
		mesh.subdivide_width = subdivisions
		mesh.subdivide_depth = subdivisions
		var material: ShaderMaterial = Materials.create(layer, staged_textures, plane_distance if perspective else 0.0)
		var carrier := MeshInstance3D.new()
		carrier.name = str(layer.id).validate_node_name()
		carrier.mesh = mesh
		carrier.material_override = material
		carrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if layer.get("cast_shadow", false) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		carrier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var offset: Array = layer.get("offset_m", [0.0, 0.0])
		var base_position := Vector3(float(offset[0]) * projection_scale, float(offset[1]) * projection_scale, -float(layer.depth_m) + float(ties[index]))
		carrier.position = base_position
		material.set_shader_parameter("depth_ray_origin_xy", Vector2(base_position.x, base_position.y))
		# Shader depth displacement must not be culled at the undisplaced quad bounds.
		if has_depth:
			var maximum_offset := maxf(absf(float(layer.depth_encoding.min_m)), absf(float(layer.depth_encoding.max_m)))
			var ray_extent := 1.0
			if perspective:
				ray_extent = maxf(1.0, maxf(absf(base_position.x) + mesh.size.x * 0.5, absf(base_position.y) + mesh.size.y * 0.5) / plane_distance)
			carrier.extra_cull_margin = maximum_offset * ray_extent + 0.05
		art_root.add_child(carrier)
		staged_records.append({
			"source": layer, "node": carrier, "material": material, "mesh": mesh,
			"base_position": base_position, "projection_scale": projection_scale,
			"plane_distance": plane_distance, "tie_offset_m": float(ties[index])
		})
	# Commit only after every texture, dimension and stage construction succeeded.
	_retire_current()
	_container = stage
	_art_root = art_root
	_records = staged_records
	_textures = staged_textures
	_texture_bytes = staged_bytes
	_manifest = manifest
	_camera_position = camera_position
	_camera_target = camera_target
	_art_basis = art_basis
	_reference_distance = reference_distance
	_pan = Vector2.ZERO
	add_child(_container)
	_load_generation += 1
	set_debug_view(_debug_view)
	set_normal_strength(_normal_strength_multiplier)
	set_emission_strength(_emission_strength_multiplier)
	set_relight_strength(_relight_strength_multiplier)
	set_depth_enabled(_depth_enabled)
	if is_instance_valid(_camera):
		configure_camera(_camera, _camera_aspect)
	_last_load_us = Time.get_ticks_usec() - started
	environment_loaded.emit(str(_manifest.environment_id))
	return {"ok": true, "errors": [], "warnings": parsed.warnings, "environment_id": _manifest.environment_id, "generation": _load_generation}

func clear_environment() -> void:
	_retire_current()
	_manifest = {}
	_load_generation += 1
	environment_cleared.emit()

func _retire_current() -> void:
	if is_instance_valid(_container):
		_container.visible = false
		if _container.get_parent() == self:
			remove_child(_container)
		_container.queue_free()
	_container = null
	_art_root = null
	_records.clear()
	_textures.clear()
	_texture_bytes = 0

func configure_camera(camera: Camera3D, aspect: float = 16.0 / 9.0) -> bool:
	if _manifest.is_empty() or camera == null or not is_finite(aspect) or aspect <= 0.0:
		return false
	_camera = camera
	_camera_aspect = aspect
	var settings: Dictionary = _manifest.get("camera", {})
	var near_m := float(settings.get("near_m", 0.1))
	var far_m := float(settings.get("far_m", 200.0))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	if _manifest.projection == "perspective":
		var base_fov := float(settings.get("fov_degrees", 2.0 * rad_to_deg(atan(float(_manifest.extent_m[1]) / (2.0 * _reference_distance)))))
		var vertical_fov := 2.0 * rad_to_deg(atan(tan(deg_to_rad(base_fov) * 0.5) / _zoom))
		camera.set_perspective(vertical_fov, near_m, far_m)
	else:
		var size_m := float(settings.get("vertical_size_m", _manifest.extent_m[1]))
		camera.set_orthogonal(size_m / _zoom, near_m, far_m)
	_update_camera_transform()
	return true

func set_camera_pan(pan_m: Vector2) -> bool:
	if not is_finite(pan_m.x) or not is_finite(pan_m.y):
		return false
	_pan = pan_m
	for record in _records:
		var parallax := float(record.source.parallax)
		var scale_at_depth := float(record.projection_scale)
		# Cancel only the authored portion of camera motion. Never round to pixels or physics ticks.
		var offset := _pan * (1.0 - parallax * scale_at_depth)
		record.node.position = record.base_position + Vector3(offset.x, offset.y, 0.0)
	_update_camera_transform()
	return true

func get_camera_pan() -> Vector2:
	return _pan

func set_camera_zoom(zoom: float) -> bool:
	if not is_finite(zoom) or zoom < 0.25 or zoom > 8.0:
		return false
	_zoom = zoom
	if is_instance_valid(_camera):
		configure_camera(_camera, _camera_aspect)
	return true

func _update_camera_transform() -> void:
	if not is_instance_valid(_camera):
		return
	var local_position := _camera_position + _art_basis * Vector3(_pan.x, _pan.y, 0.0)
	var local_camera := Transform3D(_art_basis, local_position)
	_camera.global_transform = global_transform * local_camera if is_inside_tree() else local_camera

func art_to_sector(point: Vector3) -> Vector3:
	## Convert camera-frame art coordinates (+Z towards reference camera) to canonical sector metres.
	return _art_basis * point + _camera_target

func sector_to_art(point: Vector3) -> Vector3:
	return _art_basis.inverse() * (point - _camera_target)

func set_quality(value: String) -> bool:
	if not QUALITY_SUBDIVISIONS.has(value):
		return false
	_quality = value
	for record in _records:
		var subdivisions: int = _subdivisions_for(record.source) if _depth_enabled and record.source.get("maps", {}).has("depth") else 0
		record.mesh.subdivide_width = subdivisions
		record.mesh.subdivide_depth = subdivisions
	diagnostics_changed.emit()
	return true

func _subdivisions_for(layer: Dictionary) -> int:
	return mini(int(layer.get("depth_subdivisions", 32)), int(QUALITY_SUBDIVISIONS[_quality]))

func set_debug_view(value: String) -> bool:
	if not Materials.DEBUG_VIEWS.has(value):
		return false
	_debug_view = value
	for record in _records:
		record.material.set_shader_parameter("debug_view", Materials.DEBUG_VIEWS[value])
	diagnostics_changed.emit()
	return true

func set_layer_visible(layer_id: String, value: bool) -> bool:
	for record in _records:
		if record.source.id == layer_id:
			record.node.visible = value
			diagnostics_changed.emit()
			return true
	return false

func solo_layer(layer_id: String = "") -> bool:
	var found: bool = layer_id.is_empty()
	for record in _records:
		if record.source.id == layer_id:
			found = true
	if not found:
		return false
	for record in _records:
		record.node.visible = layer_id.is_empty() or record.source.id == layer_id
	diagnostics_changed.emit()
	return true

func set_normal_strength(multiplier: float) -> bool:
	if not is_finite(multiplier) or multiplier < 0.0 or multiplier > 4.0:
		return false
	_normal_strength_multiplier = multiplier
	for record in _records:
		record.material.set_shader_parameter("normal_strength", float(record.source.get("normal_strength", 1.0)) * multiplier)
	return true

func set_emission_strength(multiplier: float) -> bool:
	if not is_finite(multiplier) or multiplier < 0.0 or multiplier > 16.0:
		return false
	_emission_strength_multiplier = multiplier
	for record in _records:
		record.material.set_shader_parameter("emission_strength", float(record.source.get("emission_strength", 1.0)) * multiplier)
	return true

func set_relight_strength(multiplier: float) -> bool:
	## Independent from normal slope: zero gives a neutral source-beauty comparison
	## on preservation=1 layers without leaving an unrequested specular highlight.
	## Default one preserves all pre-existing ES-002 response gains and specular.
	if not is_finite(multiplier) or multiplier < 0.0 or multiplier > 4.0:
		return false
	_relight_strength_multiplier = multiplier
	for record in _records:
		var gain: float = minf(4.0, float(record.source.get("relight_strength", 0.45)) * multiplier)
		record.material.set_shader_parameter("relight_strength", gain)
		record.material.set_shader_parameter("relight_specular_scale", 0.0 if multiplier == 0.0 else 1.0)
	return true

func set_depth_enabled(value: bool) -> void:
	_depth_enabled = value
	for record in _records:
		record.material.set_shader_parameter("depth_enabled", value)
		var subdivisions: int = _subdivisions_for(record.source) if value and record.source.get("maps", {}).has("depth") else 0
		record.mesh.subdivide_width = subdivisions
		record.mesh.subdivide_depth = subdivisions

func get_manifest() -> Dictionary:
	return _manifest.duplicate(true)

func get_layer_records() -> Array[Dictionary]:
	## Diagnostic values only. Never expose mutable nodes/materials through the public record list.
	var result: Array[Dictionary] = []
	for record in _records:
		var colour: Texture2D = _textures[record.source.albedo]
		result.append({
			"id": record.source.id, "depth_m": record.source.depth_m,
			"order": record.source.order, "alpha_mode": record.source.alpha_mode,
			"parallax": record.source.parallax, "visible": record.node.visible,
			"dimensions_px": [colour.get_width(), colour.get_height()],
			"channels": record.source.get("maps", {}).keys(),
			"position_art_m": [record.node.position.x, record.node.position.y, record.node.position.z],
			"tie_offset_m": record.tie_offset_m,
			"surface_kind": record.source.get("surface_kind", "albedo"),
			"estimated_depth": record.source.get("depth_encoding", {}).get("reference", "") == "estimated"
		})
	return result

func get_statistics() -> Dictionary:
	var visible_layers: int = 0
	var blend_layers: int = 0
	var triangles: int = 0
	for record in _records:
		if record.node.visible:
			visible_layers += 1
			if record.source.alpha_mode == "blend":
				blend_layers += 1
			triangles += 2 * (record.mesh.subdivide_width + 1) * (record.mesh.subdivide_depth + 1)
	return {
		"environment_id": _manifest.get("environment_id", ""),
		"generation": _load_generation, "layer_count": _records.size(),
		"visible_layers": visible_layers, "visible_blend_layers": blend_layers,
		"triangles": triangles, "unique_textures": _textures.size(),
		"logical_rgba8_texture_bytes": _texture_bytes,
		"estimated_rgba8_with_mips_bytes": int(float(_texture_bytes) * 4.0 / 3.0),
		"memory_measurement": "logical estimate; not driver-reported VRAM",
		"full_resolution_layer_viewports": 0,
		"quality": _quality, "debug_view": _debug_view,
		"last_sync_stage_ms": float(_last_load_us) / 1000.0,
		"projection": _manifest.get("projection", ""),
		"relight_strength_multiplier": _relight_strength_multiplier,
		"depth_enabled": _depth_enabled
	}

static func _back_to_front(left: Dictionary, right: Dictionary) -> bool:
	if float(left.depth_m) != float(right.depth_m):
		return float(left.depth_m) > float(right.depth_m)
	if int(left.order) != int(right.order):
		return int(left.order) < int(right.order)
	return str(left.id) < str(right.id)

static func _tie_offsets(ordered: Array[Dictionary]) -> Array[float]:
	# Render priorities would break actor/FX interleaving. Resolve exact-depth ties by a
	# bounded sub-millimetre offset in art space, never by modifying authoritative coordinates.
	var result: Array[float] = []
	result.resize(ordered.size())
	result.fill(0.0)
	var first: int = 0
	while first < ordered.size():
		var last: int = first + 1
		while last < ordered.size() and float(ordered[last].depth_m) == float(ordered[first].depth_m):
			last += 1
		var count: int = last - first
		if count > 1:
			var budget: float = 0.001
			if first > 0:
				budget = minf(budget, absf(float(ordered[first - 1].depth_m) - float(ordered[first].depth_m)) * 0.25)
			if last < ordered.size():
				budget = minf(budget, absf(float(ordered[last].depth_m) - float(ordered[first].depth_m)) * 0.25)
			for index in range(first, last):
				result[index] = budget * float(index - first) / float(count)
		first = last
	return result

static func _vec3(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

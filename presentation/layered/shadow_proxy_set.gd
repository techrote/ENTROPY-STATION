extends Node3D
## Independently authored approximate shadow geometry. This creates no physics bodies.
## Proxies use canonical sector metres; keep their placement consistent with the artwork.

const Guard = preload("res://presentation/layered/manifest_guard.gd")
const MAX_PROXIES: int = 128
var _container: Node3D
var _count: int = 0
var _preview: bool = false
var _source: Array = []

func load_proxies(proxies: Array) -> Dictionary:
	var errors: Array[String] = []
	var ids: Dictionary = {}
	if proxies.size() > MAX_PROXIES:
		errors.append("At most 128 independent shadow proxies may be resident per sector.")
	for index in proxies.size():
		var proxy: Variant = proxies[index]
		var label := "shadow_proxies[%d]" % index
		if not proxy is Dictionary:
			errors.append(label + " must be an object.")
			continue
		if not proxy.get("id") is String or str(proxy.get("id", "")).is_empty() or ids.has(proxy.get("id")):
			errors.append(label + " requires a unique, nonempty id.")
		else:
			ids[proxy.id] = true
		if not proxy.get("shape", "box") in ["box", "cylinder"]:
			errors.append(label + ".shape must be box or cylinder.")
		if not Guard.finite_array(proxy.get("position_m"), 3):
			errors.append(label + ".position_m requires three finite metres with magnitude at most 100000.")
		if not Guard.finite_array(proxy.get("size_m"), 3, true):
			errors.append(label + ".size_m requires three positive metre dimensions at most 100000 each.")
		if proxy.has("rotation_rad") and not Guard.finite_array(proxy.rotation_rad, 3):
			errors.append(label + ".rotation_rad requires three finite radians.")
		if proxy.has("light_layers") and (not Guard.finite_number(proxy.light_layers) or floor(float(proxy.light_layers)) != float(proxy.light_layers) or float(proxy.light_layers) < 1.0 or float(proxy.light_layers) > 1048575.0):
			errors.append(label + ".light_layers must be a positive 20-bit mask.")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var stage := Node3D.new()
	stage.name = "IndependentShadowProxies"
	for proxy in proxies:
		var size_m := Vector3(proxy.size_m[0], proxy.size_m[1], proxy.size_m[2])
		var mesh: PrimitiveMesh
		if proxy.get("shape", "box") == "cylinder":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = size_m.x * 0.5
			cylinder.bottom_radius = size_m.x * 0.5
			cylinder.height = size_m.y
			cylinder.radial_segments = 16
			mesh = cylinder
		else:
			var box := BoxMesh.new()
			box.size = size_m
			mesh = box
		var instance := MeshInstance3D.new()
		instance.name = str(proxy.id).validate_node_name()
		instance.mesh = mesh
		instance.position = Vector3(proxy.position_m[0], proxy.position_m[1], proxy.position_m[2])
		if proxy.has("rotation_rad"):
			instance.rotation = Vector3(proxy.rotation_rad[0], proxy.rotation_rad[1], proxy.rotation_rad[2])
		if proxy.get("shape", "box") == "cylinder":
			instance.scale.z = size_m.z / size_m.x
		instance.layers = int(proxy.get("light_layers", 1))
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var preview := StandardMaterial3D.new()
		preview.albedo_color = Color(0.1, 0.8, 0.7, 1.0)
		preview.roughness = 1.0
		instance.material_override = preview
		stage.add_child(instance)
	clear_proxies()
	_container = stage
	_count = proxies.size()
	_source = proxies.duplicate(true)
	add_child(_container)
	set_preview_enabled(_preview)
	return {"ok": true, "errors": [], "count": _count, "geometry_role": "approximate_shadow_authoring_only"}

func set_preview_enabled(value: bool) -> void:
	_preview = value
	if is_instance_valid(_container):
		for instance in _container.get_children():
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if value else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func clear_proxies() -> void:
	if is_instance_valid(_container):
		remove_child(_container)
		_container.queue_free()
	_container = null
	_count = 0
	_source = []

func get_statistics() -> Dictionary:
	return {"count": _count, "preview": _preview, "physics_bodies": 0, "role": "approximate_shadow_geometry"}

func get_source() -> Array:
	return _source.duplicate(true)

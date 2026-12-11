extends RefCounted
## One shared Shader per coverage policy; materials own parameters and texture references.

const OPAQUE: Shader = preload("res://presentation/layered/shaders/layer_opaque.gdshader")
const CUTOUT: Shader = preload("res://presentation/layered/shaders/layer_cutout.gdshader")
const BLEND: Shader = preload("res://presentation/layered/shaders/layer_blend.gdshader")
const DEBUG_VIEWS := {"lit": 0, "albedo": 1, "normal": 2, "emissive": 3, "depth": 4, "alpha": 5, "roughness": 6, "ao": 7, "material": 8}

static func create(layer: Dictionary, textures: Dictionary, perspective_distance: float = 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	match layer.alpha_mode:
		"cutout": material.shader = CUTOUT
		"blend": material.shader = BLEND
		_: material.shader = OPAQUE
	# Keep the same priority as live models and particles. Physical depth decides interleaving.
	material.render_priority = 0
	material.set_shader_parameter("albedo_texture", textures[layer.albedo])
	var maps: Dictionary = layer.get("maps", {})
	for channel in ["normal", "roughness", "ao", "depth", "material"]:
		material.set_shader_parameter("has_" + channel, maps.has(channel))
		if maps.has(channel):
			material.set_shader_parameter(channel + "_texture", textures[maps[channel]])
	material.set_shader_parameter("has_emissive", maps.has("emissive"))
	if maps.has("emissive"):
		var is_linear: bool = layer.get("emissive_color_space", "srgb") == "linear"
		material.set_shader_parameter("emissive_is_linear", is_linear)
		material.set_shader_parameter("emissive_linear_texture" if is_linear else "emissive_texture", textures[maps.emissive])
	material.set_shader_parameter("lighting_enabled", layer.get("lit", true))
	material.set_shader_parameter("baked_lit", layer.get("surface_kind", "albedo") == "baked_lit_color")
	for key in ["normal_strength", "emission_strength", "alpha_cutoff", "baked_preserve", "relight_strength"]:
		if layer.has(key):
			material.set_shader_parameter(key, float(layer[key]))
	material.set_shader_parameter("base_roughness", float(layer.get("roughness", 0.85)))
	if maps.has("depth"):
		material.set_shader_parameter("depth_min_m", float(layer.depth_encoding.min_m))
		material.set_shader_parameter("depth_max_m", float(layer.depth_encoding.max_m))
	material.set_shader_parameter("perspective_depth_scale", 1.0 / perspective_distance if perspective_distance > 0.0 else 0.0)
	return material

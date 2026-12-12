extends RefCounted
## Exact UV-registered data channels, explicitly estimated from source luminance.
const ROOT := "res://art_source/reclamation/"

static func bind(effect: ShaderMaterial, source_path: String) -> bool:
	var relative := source_path.trim_prefix(ROOT).get_basename()
	var normal_path := ROOT+"channels/"+relative+".normal.png"
	var emissive_path := ROOT+"channels/"+relative+".emissive.png"
	if not ResourceLoader.exists(normal_path) or not ResourceLoader.exists(emissive_path):return false
	var normal: Texture2D = load(normal_path)
	var emissive: Texture2D = load(emissive_path)
	var albedo: Texture2D = load(source_path)
	if normal==null or emissive==null or albedo==null:return false
	if normal.get_size()!=albedo.get_size() or emissive.get_size()!=albedo.get_size():return false
	effect.set_shader_parameter("normal_channel",normal)
	effect.set_shader_parameter("emissive_channel",emissive)
	effect.set_shader_parameter("registered_channels",true)
	return true

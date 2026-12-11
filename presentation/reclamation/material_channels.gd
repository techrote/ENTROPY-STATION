extends RefCounted
## Exact UV-registered data channels, explicitly estimated from source luminance.
const ROOT := "res://art_source/reclamation/"

static func bind(effect: ShaderMaterial, source_path: String) -> bool:
	var relative := source_path.trim_prefix(ROOT).get_basename()
	var normal_path := ROOT+"channels/"+relative+".normal.png"
	var emissive_path := ROOT+"channels/"+relative+".emissive.png"
	if not ResourceLoader.exists(normal_path) or not ResourceLoader.exists(emissive_path):return false
	effect.set_shader_parameter("normal_channel",load(normal_path))
	effect.set_shader_parameter("emissive_channel",load(emissive_path))
	effect.set_shader_parameter("registered_channels",true)
	return true

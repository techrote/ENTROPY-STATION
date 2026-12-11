shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;
#include "layer_surface.gdshaderinc"

void fragment() {
	vec4 source = texture(albedo_texture, UV);
	ALPHA = source.a;
	ESSurface surface = es_surface(source, UV);
	ALBEDO = surface.diffuse;
	EMISSION = surface.emission;
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * surface.local_normal, 0.0)).xyz);
	ROUGHNESS = clamp(surface.roughness, 0.04, 1.0);
	METALLIC = 0.0;
	SPECULAR = debug_view == 0 ? 0.3 * relight_specular_scale : 0.0;
	AO = surface.occlusion;
	AO_LIGHT_AFFECT = 0.0;
}

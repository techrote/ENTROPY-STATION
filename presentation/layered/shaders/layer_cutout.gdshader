shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;
#include "layer_surface.gdshaderinc"

void fragment() {
	vec4 source = texture(albedo_texture, UV);
	if (source.a <= 0.000001 || source.a < alpha_cutoff) { discard; }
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

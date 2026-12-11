shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;
#include "res://presentation/layered/shaders/layer_surface.gdshaderinc"

uniform sampler2D alternate_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_alternate = false;
uniform float material_fraction : hint_range(0.0, 1.0) = 0.0;
uniform float damage_fraction : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 source = texture(albedo_texture, UV);
	if (source.a <= 0.000001 || source.a < alpha_cutoff) { discard; }
	if (has_alternate) {
		source.rgb = mix(source.rgb, texture(alternate_texture, UV).rgb, material_fraction);
	}
	source.rgb *= mix(vec3(1.0), vec3(0.56, 0.43, 0.38), damage_fraction);
	ESSurface surface = es_surface(source, UV);
	ALBEDO = surface.diffuse;
	EMISSION = surface.emission;
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * surface.local_normal, 0.0)).xyz);
	ROUGHNESS = clamp(surface.roughness, 0.04, 1.0);
	METALLIC = 0.0;
	SPECULAR = debug_view == 0 ? 0.3 : 0.0;
	AO = surface.occlusion;
	AO_LIGHT_AFFECT = 0.0;
}

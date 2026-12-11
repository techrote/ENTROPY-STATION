// Colour textures are sRGB; geometric channels are linear data.
// Straight alpha is never multiplied into RGB before the lighting calculation.
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D emissive_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D emissive_linear_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D roughness_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D ao_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : filter_linear_mipmap, repeat_disable;
uniform sampler2D material_texture : filter_linear_mipmap, repeat_disable;
uniform bool has_normal = false;
uniform bool has_emissive = false;
uniform bool emissive_is_linear = false;
uniform bool has_roughness = false;
uniform bool has_ao = false;
uniform bool has_depth = false;
uniform bool has_material = false;
uniform bool depth_enabled = false;
uniform bool lighting_enabled = true;
uniform bool baked_lit = false;
uniform float normal_strength : hint_range(0.0, 4.0) = 1.0;
uniform float emission_strength : hint_range(0.0, 32.0) = 1.0;
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float baked_preserve : hint_range(0.0, 1.0) = 0.7;
uniform float relight_strength : hint_range(0.0, 4.0) = 0.45;
uniform float relight_specular_scale : hint_range(0.0, 1.0) = 1.0;
uniform float depth_min_m = 0.0;
uniform float depth_max_m = 0.0;
uniform float perspective_depth_scale = 0.0;
uniform vec2 depth_ray_origin_xy = vec2(0.0);
uniform int debug_view = 0;

vec3 es_display_data(vec3 value) {
	// Data-map previews should visually resemble the encoded image.
	return mix(value / 12.92, pow((value + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), value));
}

void vertex() {
	if (has_depth && depth_enabled) {
		float offset_m = mix(depth_min_m, depth_max_m, textureLod(depth_texture, UV, 0.0).r);
		// Preserve the reference-camera projection when reconstructing perspective depth.
		// An off-centre source carrier still reconstructs along its authored camera ray.
		// The carrier translation itself is outside VERTEX, so include that origin here.
		VERTEX.xy += (VERTEX.xy + depth_ray_origin_xy) * offset_m * perspective_depth_scale;
		VERTEX.z -= offset_m;
	}
}

struct ESSurface {
	vec3 diffuse;
	vec3 emission;
	vec3 local_normal;
	float roughness;
	float occlusion;
};

ESSurface es_surface(vec4 source, vec2 uv) {
	ESSurface surface;
	vec3 normal_value = vec3(0.5, 0.5, 1.0);
	if (has_normal) {
		normal_value = texture(normal_texture, uv).rgb;
	}
	surface.local_normal = normal_value * 2.0 - 1.0;
	surface.local_normal.xy *= normal_strength;
	surface.local_normal = normalize(surface.local_normal + vec3(0.0, 0.0, 0.00001));
	surface.roughness = has_roughness ? texture(roughness_texture, uv).r : base_roughness;
	surface.occlusion = has_ao ? texture(ao_texture, uv).r : 1.0;
	vec3 emissive_value = vec3(0.0);
	if (has_emissive) {
		emissive_value = emissive_is_linear ? texture(emissive_linear_texture, uv).rgb : texture(emissive_texture, uv).rgb;
	}
	surface.diffuse = source.rgb;
	surface.emission = emissive_value * emission_strength;
	if (baked_lit) {
		// This preserves authored illumination; it is explicitly approximate relighting.
		surface.diffuse *= relight_strength;
		surface.emission += source.rgb * baked_preserve;
	}
	if (!lighting_enabled) {
		surface.diffuse = vec3(0.0);
		surface.emission = source.rgb + emissive_value * emission_strength;
	}
	if (debug_view != 0) {
		surface.diffuse = vec3(0.0);
		surface.occlusion = 1.0;
		if (debug_view == 1) { surface.emission = source.rgb; }
		if (debug_view == 2) { surface.emission = es_display_data(normal_value); }
		if (debug_view == 3) { surface.emission = emissive_value * emission_strength; }
		if (debug_view == 4) { surface.emission = es_display_data(vec3(has_depth ? texture(depth_texture, uv).r : 0.5)); }
		if (debug_view == 5) { surface.emission = es_display_data(vec3(source.a)); }
		if (debug_view == 6) { surface.emission = es_display_data(vec3(surface.roughness)); }
		if (debug_view == 7) { surface.emission = es_display_data(vec3(has_ao ? texture(ao_texture, uv).r : 1.0)); }
		if (debug_view == 8) { surface.emission = es_display_data(has_material ? texture(material_texture, uv).rgb : vec3(0.0)); }
	}
	return surface;
}

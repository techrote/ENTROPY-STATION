shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Optional local heat shimmer. The copied screen contains opaque colour only.
// Transparent particles/glass are not refracted; this limitation is intentional.
uniform sampler2D scene_colour : hint_screen_texture, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform float strength : hint_range(0.0, 0.02) = 0.002;
uniform float opacity : hint_range(0.0, 1.0) = 0.20;

float view_distance(vec2 uv, float d, mat4 inverse_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inverse_projection * vec4(ndc, 1.0);
	return -v.z / max(abs(v.w), 0.000001) * sign(v.w);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = (1.0 - smoothstep(0.1, 1.0, dot(p, p)));
	vec2 wave = vec2(sin(UV.y * 31.0 + TIME * 2.3), cos(UV.x * 23.0 - TIME * 1.8));
	vec2 offset_uv = clamp(SCREEN_UV + wave * strength * edge, vec2(0.001), vec2(0.999));
	float sample_distance = view_distance(offset_uv, texture(scene_depth, offset_uv).r, INV_PROJECTION_MATRIX);
	float surface_distance = -VERTEX.z;
	// Do not pull a nearer opaque foreground silhouette into the shimmer.
	if (sample_distance + 0.03 < surface_distance) {
		offset_uv = SCREEN_UV;
	}
	ALBEDO = textureLod(scene_colour, offset_uv, 0.0).rgb;
	ALPHA = edge * opacity;
}

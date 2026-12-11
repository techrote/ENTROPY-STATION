shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform float radiance : hint_range(0.0, 12.0) = 2.4;
uniform float elongation : hint_range(1.0, 12.0) = 1.0;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.x *= elongation;
	float radial = dot(q, q);
	float halo = exp(-radial * 3.2);
	float core = exp(-radial * 15.0);
	ALBEDO = COLOR.rgb * radiance * (0.35 * halo + 0.65 * core);
	ALPHA = COLOR.a * (1.0 - smoothstep(0.05, 1.0, radial));
}

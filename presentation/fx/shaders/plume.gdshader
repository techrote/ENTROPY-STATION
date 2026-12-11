shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;

// Straight-alpha, camera-facing particles at actual 3D positions.
// GPUParticles3D transform alignment supplies the billboard, not a screen overlay.
uniform float density : hint_range(0.0, 1.0) = 0.42;
uniform float noise_scale : hint_range(1.0, 12.0) = 4.0;
uniform float drift = 0.24;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), u.x), u.y);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	float edge = (1.0 - smoothstep(0.12, 1.0, r2));
	vec2 flow = UV * noise_scale + vec2(TIME * drift, -TIME * drift * 0.61);
	float wisps = 0.60 * noise2(flow) + 0.28 * noise2(flow * 2.13 + 7.1) + 0.12;
	ALBEDO = COLOR.rgb;
	NORMAL = normalize(vec3(q * 0.24, sqrt(max(0.01, 1.0 - r2 * 0.4))));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = clamp(COLOR.a * density * edge * wisps, 0.0, 0.78);
}

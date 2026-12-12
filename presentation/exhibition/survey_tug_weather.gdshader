shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 paint_colour : source_color = vec4(0.48, 0.45, 0.34, 1.0);
uniform vec4 rust_colour : source_color = vec4(0.19, 0.105, 0.055, 1.0);
uniform float wear : hint_range(0.0, 1.0) = 0.42;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.48;
varying vec3 hull_point;
float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x),
		mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x),
		mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	hull_point = VERTEX;
}
void fragment() {
	float broad = noise3(hull_point * 3.7 + vec3(7.0, 11.0, 3.0));
	float fine = noise3(hull_point * 62.0);
	float pits = smoothstep(0.50, 0.82, broad + (fine - 0.5) * 0.25 + wear * 0.18);
	float scratches = smoothstep(0.78, 0.94, noise3(hull_point * vec3(5.0, 100.0, 46.0)));
	ALBEDO = mix(paint_colour.rgb * (0.76 + fine * 0.3), rust_colour.rgb, pits * wear);
	ALBEDO = mix(ALBEDO, vec3(0.24, 0.25, 0.23), scratches * 0.26);
	ROUGHNESS = clamp(0.72 + pits * 0.22 + fine * 0.06, 0.0, 1.0);
	METALLIC = metallic_base * (1.0 - pits * 0.65);
}

shader_type canvas_item;
render_mode unshaded;

uniform vec4 cold_colour : source_color = vec4(0.055, 0.105, 0.15, 1.0);
uniform vec4 warm_colour : source_color = vec4(0.13, 0.075, 0.038, 1.0);
uniform float pressure = 0.0;
uniform float time_rate = 0.018;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
void fragment() {
	vec2 uv = UV;
	float clouds = noise(uv * vec2(6.0, 3.0) + vec2(TIME * time_rate, 0.0));
	clouds += 0.45 * noise(uv * vec2(16.0, 10.0) - vec2(TIME * time_rate * 0.4, 0.0));
	float below = smoothstep(0.2, 0.95, uv.y);
	vec3 sky = mix(vec3(0.006, 0.011, 0.019), cold_colour.rgb, below * clouds * 0.62);
	float star = step(0.997, hash(floor(uv * vec2(1800.0, 800.0))));
	sky += vec3(0.4, 0.51, 0.58) * star * (1.0 - below * 0.65) * 0.55;
	sky += warm_colour.rgb * pressure * clouds * 0.08;
	COLOR = vec4(sky, 1.0);
}

shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 tint : source_color = vec4(0.28, 0.72, 0.59, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float phase = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float rings = pow(max(0.0, cos(radius * 25.0 - TIME * 0.22 - phase)), 22.0);
	float line_x = 1.0 - smoothstep(0.004, 0.017, abs(p.x));
	float line_y = 1.0 - smoothstep(0.004, 0.017, abs(p.y));
	float border = (1.0 - smoothstep(0.88, 0.93, max(abs(p.x), abs(p.y))));
	float scan = 0.55 + 0.45 * sin(UV.y * 320.0 + TIME * 8.0);
	float sweep = pow(max(0.0, cos(atan(p.y, p.x) - TIME * 0.3 - phase)), 36.0);
	float marks = max(rings * 0.45, max(line_x, line_y) * 0.45);
	float signal = (marks + sweep * 0.20 + 0.035) * border * scan;
	ALBEDO = tint.rgb * 1.8;
	ALPHA = clamp(signal * intensity, 0.0, 0.45);
}

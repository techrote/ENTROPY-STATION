shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_back, shadows_disabled;

uniform sampler2D completed_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool assistance_enabled = true;
uniform vec4 survey_colour : source_color = vec4(0.38, 0.82, 0.78, 0.30);

void fragment() {
	if (!assistance_enabled) {
		discard;
	}
	float scene_sample = textureLod(completed_depth, SCREEN_UV, 0.0).r;
	vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_sample, 1.0);
	float scene_distance = -scene_view.z / scene_view.w;
	float explorer_distance = -VERTEX.z;
	// Retain the ordinary actor and foreground depth. This second material pass
	// contributes only where a completed nearer opaque surface actually hides it.
	if (scene_distance + 0.045 >= explorer_distance) {
		discard;
	}
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.3);
	float scan = step(0.48, fract((FRAGCOORD.x + FRAGCOORD.y) / 7.0));
	ALBEDO = survey_colour.rgb;
	EMISSION = survey_colour.rgb * 0.15;
	ALPHA = survey_colour.a * (0.18 + edge * 0.82) * (0.52 + scan * 0.48);
}

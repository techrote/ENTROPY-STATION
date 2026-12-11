shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D coverage_texture : filter_linear_mipmap, repeat_disable;
uniform float opacity : hint_range(0.0, 1.0) = 0.2;
void fragment() {
	ALBEDO = vec3(0.025, 0.035, 0.05);
	ALPHA = texture(coverage_texture, UV).a * opacity;
}

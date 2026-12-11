shader_type canvas_item;
render_mode unshaded;

// These image-space slope/emission estimates are presentation only, not metric
// depth or collision. Authored geometry remains the separate physical source.
uniform float power_fraction = 0.15;
uniform float ambient_strength = 0.8;
uniform float relief_strength = 0.4;
uniform float emissive_strength = 0.3;
uniform float alpha_cutoff = 0.015;
uniform bool relief_enabled = true;
uniform float selection_contrast = 0.0;
uniform bool registered_channels = false;
uniform sampler2D normal_channel : hint_normal, filter_linear_mipmap;
uniform sampler2D emissive_channel : source_color, filter_linear_mipmap;
uniform vec2 actor_light_position = vec2(-10000.0);
uniform vec4 actor_light_colour : source_color = vec4(0.36,0.72,0.8,1.0);
varying vec2 world_position;
varying vec4 layer_modulation;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
	layer_modulation = COLOR;
}

float luminance(vec3 c) { return dot(c,vec3(0.2126,0.7152,0.0722)); }
void fragment() {
	vec4 sampled = texture(TEXTURE, UV);
	if (sampled.a < alpha_cutoff) { discard; }
	vec3 normal_proxy = vec3(0.0,0.0,1.0);
	if (relief_enabled && registered_channels) {
		normal_proxy = normalize(texture(normal_channel,UV).rgb*2.0-1.0);
	} else if (relief_enabled) {
		vec2 pixel = TEXTURE_PIXEL_SIZE;
		float h_left = luminance(texture(TEXTURE,UV-vec2(pixel.x,0.0)).rgb);
		float h_right = luminance(texture(TEXTURE,UV+vec2(pixel.x,0.0)).rgb);
		float h_up = luminance(texture(TEXTURE,UV-vec2(0.0,pixel.y)).rgb);
		float h_down = luminance(texture(TEXTURE,UV+vec2(0.0,pixel.y)).rgb);
		normal_proxy = normalize(vec3((h_left-h_right)*relief_strength,(h_up-h_down)*relief_strength,1.0));
	}
	float face = max(0.0,dot(normal_proxy,normalize(vec3(-0.4,-0.7,1.0))));
	vec3 lit = sampled.rgb * (ambient_strength+0.22*face);
	float hot = smoothstep(0.43,0.8,sampled.r)*smoothstep(0.12,0.35,sampled.r-sampled.b);
	float cyan = smoothstep(0.35,0.7,sampled.g)*smoothstep(0.1,0.3,sampled.g-sampled.r);
	vec3 emitted = registered_channels ? texture(emissive_channel,UV).rgb : sampled.rgb*(hot+cyan);
	lit += emitted * emissive_strength * power_fraction;
	float light = 1.0-smoothstep(0.0,480.0,length(world_position-actor_light_position));
	lit += sampled.rgb * actor_light_colour.rgb * light * light * 0.23;
	lit += vec3(0.10,0.18,0.19)*selection_contrast*(0.35+0.65*luminance(sampled.rgb));
	COLOR = vec4(lit,sampled.a) * layer_modulation;
}

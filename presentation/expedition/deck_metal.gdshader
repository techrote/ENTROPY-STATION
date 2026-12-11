shader_type spatial;

uniform vec4 base_tint : source_color = vec4(0.322, 0.376, 0.357, 1.0);
varying vec3 registered_surface_m;

float grain_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	registered_surface_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Restrained metre-scale patina on the added physical deck mesh only.
	// No time term, baked light or modification of the selected source plates.
	float grain = grain_hash(floor(registered_surface_m * 34.0));
	float patches = grain_hash(floor(registered_surface_m * vec3(1.4, 4.0, 3.0)));
	float wear = smoothstep(0.68, 0.94, patches) * smoothstep(0.35, 0.82, grain);
	vec3 steel = base_tint.rgb * (0.79 + grain * 0.32);
	ALBEDO = mix(steel, vec3(0.19, 0.11, 0.065), wear * 0.34);
	METALLIC = 0.34 - wear * 0.15;
	ROUGHNESS = 0.69 + grain * 0.23;
}

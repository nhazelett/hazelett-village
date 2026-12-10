shader_type spatial;
// Grass tufts lean and ripple in a gentle breeze (A9). Same flat vertex colors as before.

uniform float strength = 0.06;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + base.x * 0.05 + base.z * 0.03);
	float wave = sin(TIME * 2.1 + base.x * 0.35 + base.z * 0.22) * gust;
	float bend = VERTEX.y * VERTEX.y * 9.0;
	VERTEX.x += (wave * 0.8 + 0.5 * gust) * strength * bend;
	VERTEX.z += sin(TIME * 1.7 + base.z * 0.4) * strength * 0.4 * bend;
}

void fragment() {
	ALBEDO = to_linear(COLOR.rgb);
	ROUGHNESS = 1.0;
}

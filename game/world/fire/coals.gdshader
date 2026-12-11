shader_type spatial;
// A18-fire: the glowing bed of embers under the flames (a flat disc).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float pulse = noise(p * 5.0 + vec2(TIME * 0.6, -TIME * 0.4)) * 0.6 + noise(p * 11.0 - TIME * 0.9) * 0.4;
	float a = (1.0 - smoothstep(0.15, 1.0, r)) * (0.55 + pulse * 0.6) * strength;
	ALBEDO = mix(vec3(0.9, 0.18, 0.02), vec3(1.0, 0.6, 0.15), pulse * (1.0 - r)) * a;
}

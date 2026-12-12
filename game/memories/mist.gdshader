shader_type canvas_item;
render_mode unshaded;

// A soft curl at the edge of the frame as we leave the fire. The album
// clock drives it, so the same frame makes the same postcard after a seek.
uniform float clock;
uniform float moment;

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float radius = dot(p, p);
	float edge = smoothstep(0.20, 1.85, radius);
	float drift = 0.5 * sin(6.0*p.x + clock) + 0.4 * sin(5.0*p.y + clock*1.6);
	float wisp = 0.5 + 0.5 * sin(9.0*p.x + 5.0*p.y + drift * 4.0 + clock * 1.7);
	float entry = 1.0 - smoothstep(0.0, 2.4, clock);
	float bloom = 1.0 - smoothstep(0.0, 1.6, abs(clock - moment));
	float smoke = entry * wisp * smoothstep(0.04, 0.85, radius);
	vec3 night = mix(vec3(0.015,0.066,0.094), vec3(0.16,0.10,0.05), bloom);
	vec3 fog = mix(vec3(0.24,0.56,0.60), vec3(0.78,0.91,0.82), wisp);
	COLOR = vec4(mix(night, fog, smoke), 0.58 * edge + 0.34 * smoke);
}

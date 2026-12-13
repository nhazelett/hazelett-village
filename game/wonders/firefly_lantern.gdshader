shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float seconds;
uniform float together;
varying vec3 tint;
varying float glow;

void vertex() {
	// Nine independent insects per instance. UV2 carries two baked hashes
	// for each insect, identical on the four corners of its little quad.
	float seed = UV2.x + float(INSTANCE_ID) * 0.61803399;
	float h = fract(seed * 11.73 + UV2.y);
	float k = fract(seed * 3.83 + UV2.y * 5.61);
	float a = 6.283185 * fract(seed);
	float b = 6.283185 * k;
	float t = seconds;
	float wing = a + t * (0.74 + h * 0.49);
	float field = INSTANCE_CUSTOM.x;
	vec3 p = MODEL_MATRIX[3].xyz;
	float spread = mix(1.0 + 0.48 * smoothstep(39.0, 53.0, t), 3.6, field);
	p.xz += spread * (vec2(cos(a),sin(a)) * (0.35 + 1.35 * h) +
		vec2(sin(wing),cos(b + 0.84 * t)) * 0.54);
	p.y += 0.64 * sin(b + 0.39 * t) + 0.40 * cos(wing + b) + 0.13 * sin(wing * 2.7);
	p.y += field * (h + 2.8 * smoothstep(36.0, 49.0, t));
	float outwards = length(p.xz);
	float onset = mix(3.0 * k + 0.032 * outwards, 7.0 * k, field);
	float fade = smoothstep(onset, onset + 4.5, t) * (1.0 - smoothstep(48.0 - 6.0 * field + h * 5.0, 57.5 - field * 6.0, t));
	float blink = 0.5 + 0.5 * cos(t * (1.98 + h * 1.15) + a * 7.0);
	float wave = 0.5 + 0.5 * cos(2.0 * (t - 37.8) + 0.39 * outwards - 0.26 * p.y);
	float fire = mix(blink, wave, 0.65 * together * (1.0 - field));
	vec3 eye = (VIEW_MATRIX * vec4(p,1.0)).xyz;
	float d = length(eye);
	glow = fade * (0.08 + 0.92 * smoothstep(0.13, 0.98, fire)) * (0.6 + 0.4 * h);
	glow *= smoothstep(1.2, 3.5, d) * (1.0 - smoothstep(64.0, 155.0, d));
	tint = mix(vec3(1.0, 0.43, 0.045), vec3(1.0, 0.91, 0.23), k);
	if (h > 0.91) { tint = vec3(0.65,1.0,0.44); }
	float size = (0.31 + 0.027 * min(d, 51.0)) * (0.72 + 0.6 * h);
	eye.xy += VERTEX.xy * size;
	POSITION = PROJECTION_MATRIX * vec4(eye,1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q,q);
	float dot_light = exp(-64.0 * r2);
	float haze = 0.53 * exp(-15.0 * r2) + 0.13 * exp(-4.9 * r2);
	ALBEDO = haze * tint + dot_light * mix(tint,vec3(1.0,0.98,0.77),0.53) * 2.45;
	ALPHA = glow;
}

shader_type spatial;
// A18-fire: one soft sheet of flame. Shape comes from rising noise, colour
// from heat (white-gold at the root, orange, then red at the licking tips).
// Turns around the up axis to face the camera, so a few sheets at different
// spots read as a full, deep fire from any side. Works on GL Compatibility.
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;

uniform float seed = 0.0;
uniform float speed = 1.0;
uniform float strength : hint_range(0.0, 3.0) = 1.0; // fire_strength * flare
uniform float glow = 1.6;       // how bright the colours burn
uniform float opacity = 0.55;   // how much the flame hides what's behind it
uniform float sway = 0.35;      // sideways lick near the top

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	// Y-axis billboard (same maths as StandardMaterial3D BILLBOARD_FIXED_Y).
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y); // y = 0 at the root, 1 at the tip
	float t = TIME * speed + seed * 17.0;
	float lick = (fbm(vec2(uv.y * 1.8 - t * 0.9, seed * 3.1)) - 0.5) * sway * uv.y * 2.0;
	float x = (uv.x - 0.5 + lick) * 2.0;
	// Teardrop body: wide, round root that narrows to a tongue.
	float width = mix(0.78, 0.08, pow(uv.y, 0.75)) * (0.75 + 0.25 * smoothstep(0.0, 0.18, uv.y));
	float body = 1.0 - smoothstep(width * 0.35, width, abs(x));
	// Rising turbulence eats holes into the body, faster near the top.
	float n = fbm(vec2(x * 1.5 + seed, uv.y * 2.0 - t * 1.7));
	float n2 = fbm(vec2(x * 3.3 - seed, uv.y * 4.2 - t * 2.8));
	float turb = n * 0.6 + n2 * 0.4;
	float flame = body * (1.25 - uv.y) + (turb - 0.5) * (0.55 + uv.y * 0.6);
	flame = smoothstep(0.28, 0.68, flame);
	flame *= smoothstep(0.0, 0.07, uv.y) * smoothstep(1.0, 0.82, uv.y);
	flame = clamp(flame * strength, 0.0, 1.0);
	// Heat: hottest low and in the middle.
	float heat = clamp(flame * (1.15 - uv.y * 0.85) * (1.0 - abs(x) * 0.45), 0.0, 1.0);
	vec3 red = vec3(0.75, 0.12, 0.02);
	vec3 orange = vec3(1.0, 0.42, 0.06);
	vec3 gold = vec3(1.0, 0.78, 0.30);
	vec3 white = vec3(1.0, 0.95, 0.80);
	vec3 col = mix(red, orange, smoothstep(0.05, 0.35, heat));
	col = mix(col, gold, smoothstep(0.35, 0.65, heat));
	col = mix(col, white, smoothstep(0.7, 0.95, heat));
	ALBEDO = col * flame * glow;
	ALPHA = flame * opacity * (0.5 + heat * 0.5);
}

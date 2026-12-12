shader_type spatial;
// A20: painted expressions laid over a Meshy face. UV2 is a front projection
// of the head in its rest pose (face_paint.gd), so the paint rides the skin.
// Each layer's alpha is a soft mask around the eyes, brows or mouth.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D mood_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D blink_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D mouth_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool sleep_smile = false;
uniform float mood : hint_range(0.0, 1.0) = 0.0;
uniform float blink : hint_range(0.0, 1.0) = 0.0;
uniform float mouth : hint_range(0.0, 1.0) = 0.0;

vec4 over(vec4 base, vec4 top) {
	float a = top.a + base.a * (1.0 - top.a);
	vec3 rgb = a > 0.0001 ? (top.rgb * top.a + base.rgb * base.a * (1.0 - top.a)) / a : vec3(0.0);
	return vec4(rgb, a);
}

void fragment() {
	vec2 uv = UV2;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		discard;
	}
	vec4 c = vec4(0.0);
	if (mood > 0.0) {
		vec4 m = texture(mood_tex, uv);
		c = over(c, vec4(m.rgb, m.a * mood));
	}
	if (blink > 0.0) {
		vec4 b = texture(blink_tex, uv);
		c = over(c, vec4(b.rgb, b.a * blink));
	}
	if (mouth > 0.0) {
		vec4 o = texture(mouth_tex, uv);
		c = over(c, vec4(o.rgb, o.a * mouth));
	}
	// Close Hale's baked grin under the moustache only while he sleeps.
	if (sleep_smile) {
		float x = abs(uv.x - 0.5);
		float y = uv.y - 0.637 + 0.80 * x * x;
		float mask = (1.0 - smoothstep(0.151, 0.181, x))
			* (1.0 - smoothstep(0.039, 0.057, abs(y)));
		float smile = (1.0 - smoothstep(0.003, 0.010, abs(y)))
			* (1.0 - smoothstep(0.099, 0.143, x));
		vec3 skin = OUTPUT_IS_SRGB ? vec3(0.84, 0.55, 0.46) : vec3(0.674, 0.263, 0.179);
		vec3 lip = OUTPUT_IS_SRGB ? vec3(0.42, 0.21, 0.15) : vec3(0.147, 0.036, 0.020);
		c = over(c, vec4(mix(skin, lip, smile), mask));
	}
	if (c.a < 0.004) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
}

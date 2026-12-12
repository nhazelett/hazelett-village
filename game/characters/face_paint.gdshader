shader_type spatial;
// A20: painted expressions laid over a Meshy face. UV2 is a front projection
// of the head in its rest pose (face_paint.gd), so the paint rides the skin.
// Each layer's alpha is a soft mask around the eyes, brows or mouth.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D mood_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D blink_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D mouth_tex : source_color, filter_linear_mipmap, repeat_disable;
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
	if (c.a < 0.004) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
}

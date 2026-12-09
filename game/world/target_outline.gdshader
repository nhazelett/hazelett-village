shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;

// A narrow back-face shell. Pixel width stays legible on a stick and on a tall pine.
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec2 edge = (PROJECTION_MATRIX * vec4(n, 0.0)).xy * VIEWPORT_SIZE;
	clip.xy += edge / max(length(edge), 0.001) * (3.5 / VIEWPORT_SIZE) * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = vec3(1.0, 0.79, 0.44);
	ALPHA = 0.53;
}

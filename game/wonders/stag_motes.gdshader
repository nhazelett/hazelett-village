shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Screen-facing quads, with a pin of warm light inside a much fainter halo.
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * size, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * size, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * size, 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r = dot(p,p);
	float core = exp(-38.0 * r);
	float glint = exp(-26.0 * min(p.x,p.y) - 3.5 * max(p.x,p.y));
	ALBEDO = COLOR.rgb * (1.8 * core + 0.26 * exp(-4.8 * r) + 0.56 * glint);
	ALPHA = COLOR.a;
}

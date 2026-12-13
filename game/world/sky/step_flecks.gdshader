shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;
// One batch. Custom red selects a silhouette, green fades the contact.
varying flat vec2 kind_alpha;
void vertex() {
	kind_alpha = INSTANCE_CUSTOM.rg;
}
void fragment() {
	vec2 p = UV*2.0-1.0;
	float d = dot(p,p);
	float opacity = kind_alpha.y;
	vec3 tint;
	if (kind_alpha.x < .17) {
		float feather = max(0.0,1.0-d);
		opacity *= feather*feather;
		tint = vec3(.92,.73,.51);
	} else if (kind_alpha.x < .50) {
		opacity *= 1.0-smoothstep(.82,1.0,abs(p.x)+abs(p.y));
		tint = mix(vec3(.25,.115,.044),vec3(.59,.333,.081),step(.0,p.y));
	} else if (kind_alpha.x < .84) {
		float width = max(.026,fwidth(d));
		opacity *= 1.0-smoothstep(.016,.04+width,abs(d-.82));
		tint = vec3(.46,.87,.88);
	} else {
		opacity *= 1.0-smoothstep(.54,1.0,d);
		tint = vec3(.72,.95,1.0);
	}
	NORMAL = VIEW_MATRIX[1].xyz;
	ALBEDO = tint;
	ALPHA = opacity;
}

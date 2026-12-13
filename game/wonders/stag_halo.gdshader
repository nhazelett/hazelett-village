shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform float intensity;
varying float tip;

void vertex() {
	// Each pair of billboards follows the matching points on the two antlers.
	tip = smoothstep(6.0, 15.0, float(INSTANCE_ID));
	MODELVIEW_MATRIX = mat4(vec4(1.0,0.0,0.0,0.0), vec4(0.0,1.0,0.0,0.0),
		vec4(0.0,0.0,1.0,0.0), MODELVIEW_MATRIX[3]);
	VERTEX.xy *= 0.54;
}

void fragment() {
	vec2 delta = UV * 2.0 - 1.0;
	ALBEDO = mix(vec3(1.0,0.64,0.21), vec3(0.3,1.0,0.91), tip);
	ALPHA = intensity * pow(max(0.0, 1.0 - dot(delta,delta)), 3.5);
}

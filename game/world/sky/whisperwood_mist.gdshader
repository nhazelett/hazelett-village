shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 fog_color : source_color;
uniform float opacity;
uniform float wind;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float feather = 1.0 - smoothstep(0.15, 1.0, length(p));
	float slide = world_pos.x * 0.23 + world_pos.z * 0.12 - TIME * wind;
	float cloud = 0.68 + 0.22 * sin(slide) + 0.09 * cos(slide * 2.13 + p.y * 5.0);
	ALBEDO = fog_color.rgb;
	// Dissolve the near edge before the camera can see a sheet meet the soil.
	ALPHA = feather * cloud * opacity * smoothstep(4.0, 12.0, length(VERTEX));
}

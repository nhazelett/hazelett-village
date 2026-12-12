// Packed masks, deliberately sampled as data. Mipmaps average out tiny
// strokes on distant slopes. Both the ground and blades sample the same hills.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D roots : repeat_disable, filter_linear, hint_default_black;
uniform float valley_size = 640.0;
uniform vec4 wood_bounds;
uniform float wood_edge = 10.0;
uniform vec4 wood_tint;

float canopy(vec2 p) {
	vec2 inset = min(p - wood_bounds.xy, wood_bounds.zw - p);
	return smoothstep(0.0, wood_edge, min(inset.x, inset.y));
}

vec3 pasture(float hills, float patch, float woods) {
	float growth = smoothstep(.24, .73, hills * .66 + patch * .34);
	vec3 grass = mix(vec3(.395,.509,.395), vec3(.554,.648,.453), growth);
	grass = mix(grass, vec3(.654,.686,.481), smoothstep(.55,.84,patch)*.54);
	// Keep variation in the moss under the cool Whisperwood canopy.
	return mix(grass, grass * vec3(.62,.72,.77) + wood_tint.rgb * .27, woods);
}

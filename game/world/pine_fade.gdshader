shader_type spatial;

// The local orbit camera publishes its aim point. Each batched pine computes
// one opacity from its own scale and distance to the finite sightline.
global uniform vec3 orbit_pivot;
// A17: Meshy pines carry a painted texture; the crown is everything above the trunk.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float trunk_top = 1.4;
uniform vec4 wood_bounds;
uniform float wood_edge;
uniform float crown_width = 1.0;
uniform vec4 wood_tint;
varying flat float coverage;
varying flat float woods;
varying float crown;

void vertex() {
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	vec3 sight = orbit_pivot - eye;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 inset = min(base.xz - wood_bounds.xy, wood_bounds.zw - base.xz);
	woods = smoothstep(0.0, wood_edge, min(inset.x, inset.y));
	float size = length(MODEL_MATRIX[1].xyz);
	float t = clamp(dot(base.xz - eye.xz, sight.xz) / max(dot(sight.xz, sight.xz), 0.0001), 0.0, 1.0);
	vec3 nearest = eye + t * sight;
	float height = (nearest.y - base.y) / size;
	// Match the tapered crown, with a soft border around the player's silhouette.
	float radius = size * clamp(2.4 - 0.31 * max(height - 1.3, 0.0), 0.32, 2.4);
	float spread = mix(1.0, crown_width, woods * smoothstep(2.1, 4.0, height));
	radius *= spread;
	float outside = max(distance(nearest.xz, base.xz) - radius, size * max(-height, height - 8.9));
	coverage = smoothstep(-0.1, 0.65, outside);
	crown = step(trunk_top, VERTEX.y);
	// Extend only the high boughs. Trunks, targets and walking space stay clear.
	VERTEX.xz *= mix(1.0, crown_width, woods * smoothstep(2.1, 4.0, VERTEX.y));
	// A9 wind: crowns sway slowly, trunk base stays planted. Phase varies per tree.
	float h = clamp(VERTEX.y / 9.6, 0.0, 1.0);
	float sway = sin(TIME * 0.9 + base.x * 0.13 + base.z * 0.09) + 0.35 * sin(TIME * 2.3 + base.z * 0.21);
	VERTEX.x += sway * 0.16 * h * h;
	VERTEX.z += sin(TIME * 0.7 + base.x * 0.11) * 0.07 * h * h;
}

void fragment() {
	// Ordered coverage keeps opaque depth and fog in GL Compatibility.
	const float bayer[16] = float[16](0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5.);
	ivec2 pixel = ivec2(FRAGCOORD.xy) % 4;
	if (crown > 0.5 && coverage < (bayer[pixel.y * 4 + pixel.x] + 0.5) / 16.0) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * tint.rgb * mix(vec3(1.0), wood_tint.rgb, woods * 0.83);
	ROUGHNESS = 1.0;
}

shader_type spatial;

// Move the posed fabric onto the plank and around its front edge. Work in
// metres after skinning, so the same corner fits different rigs and outfits.
uniform sampler2D cloth : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 edge;
uniform vec3 forward;

void vertex() {
	vec3 relative = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - edge;
	float front = dot(relative, forward);
	float top = relative.y;
	// Project diagonally. A rounded lip leaves room for the triangles
	// spanning the corner, while the flat part stays in contact.
	float radius = 0.085;
	float near_corner = max(0.0, radius - abs(top - front));
	float push = 0.002 - max(top, front) + 0.25 * near_corner * near_corner / radius;
	// Ease into contact instead of collapsing neighbouring folds to one point.
	float shift = 0.5 * (push + sqrt(push * push + 0.0016)) * (1.0 - smoothstep(0.0, 0.10, -push));
	if (shift > 0.0) {
		VERTEX += inverse(mat3(MODEL_MATRIX)) * ((forward + vec3(0.0, 1.0, 0.0)) * shift);
	}
}

void fragment() {
	ALBEDO = texture(cloth, UV).rgb * tint.rgb;
	ROUGHNESS = 0.9;
}

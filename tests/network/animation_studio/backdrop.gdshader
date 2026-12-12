shader_type canvas_item;
render_mode unshaded;
uniform vec4 glow : source_color = vec4(0.3, 0.41, 0.41, 1.0);
uniform vec4 edge : source_color = vec4(0.05, 0.10, 0.12, 1.0);
uniform float center = 0.61;
void fragment() {
	vec2 uv = UV - vec2(center, 0.41);
	uv.x *= 1.29;
	float radial = 1.0 - smoothstep(0.02, 0.69, length(uv));
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
	vec3 c = mix(edge.rgb, glow.rgb, radial * 0.93);
	COLOR = vec4(c + (grain - 0.5) * 0.012, 1.0);
}

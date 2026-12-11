shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

uniform vec4 tint : source_color;
uniform float strength;
uniform float rim_power;

void fragment() {
	float rim = pow(max(0.0, 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)))), rim_power);
	ALBEDO = tint.rgb;
	ALPHA = min(1.0, strength * mix(0.30, 1.0, rim));
}

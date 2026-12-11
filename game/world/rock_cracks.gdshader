shader_type spatial;
render_mode cull_back;
uniform float damage = 0.25;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
varying vec3 rock_pos;
void vertex() {
	rock_pos = VERTEX;
}
void fragment() {
	float angle = atan(rock_pos.z, rock_pos.x);
	float zig = sin(rock_pos.y * 18.0) * 0.12 + sin(rock_pos.y * 31.0) * 0.06;
	float seam = abs(sin(angle * 2.0 + zig + rock_pos.y * 0.55));
	float cut = 1.0 - smoothstep(0.016, 0.034 + damage * 0.065, seam);
	cut *= smoothstep(0.76 - damage, 0.95 - damage, rock_pos.y);
	ALBEDO = mix(texture(albedo_tex, UV).rgb * tint.rgb, vec3(0.075, 0.065, 0.07), cut);
	ROUGHNESS = 1.0;
}

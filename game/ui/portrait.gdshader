shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment() {
	vec2 p = (UV-.5)*vec2(6.,4.);
	float haze = exp(-dot(p,p)*.79);
	vec3 sand = mix(vec3(.55,.46,.35),vec3(.95,.86,.71),haze);
	sand *= 1.-.38*exp(-dot(p*vec2(2.9,19.)-vec2(0.,19.),p*vec2(2.9,19.)-vec2(0.,19.)));
	ALBEDO = OUTPUT_IS_SRGB ? sand : pow(sand,vec3(2.2));
}

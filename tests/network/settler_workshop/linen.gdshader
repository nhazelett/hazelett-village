shader_type canvas_item;
render_mode unshaded;
uniform vec4 edge:source_color;
uniform vec4 glow:source_color;
uniform vec4 feet;
uniform vec2 contact;
uniform vec2 scale_m;
float shade(vec2 p) {
	return exp(-dot(p,p));
}
void fragment() {
	vec2 p = UV - vec2(.50,.405);
	p.x *= 1.17;
	float mist = 1.-smoothstep(.065,.74,length(p));
	float grain = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	vec3 base = mix(edge.rgb,glow.rgb,mist*.94);
	if (scale_m.y>0.) {
		vec2 a = (UV-feet.xy)*scale_m;
		vec2 b = (UV-feet.zw)*scale_m;
		base *= 1.-.30*shade((a+b)*.5/vec2(.54,.058));
		base *= 1.-.56*contact.x*shade(a/vec2(.15,.021));
		base *= 1.-.56*contact.y*shade(b/vec2(.15,.021));
	}
	COLOR = vec4(base+(grain-.5)*.021,1.);
}

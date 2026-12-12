shader_type canvas_item;
render_mode unshaded;
uniform vec4 edge:source_color;
uniform vec4 glow:source_color;
void fragment() {
	vec2 p = UV - vec2(.50,.405);
	p.x *= 1.17;
	float mist = 1.-smoothstep(.065,.74,length(p));
	float grain = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	vec3 base = mix(edge.rgb,glow.rgb,mist*.94);
	COLOR = vec4(base+(grain-.5)*.021,1.);
}

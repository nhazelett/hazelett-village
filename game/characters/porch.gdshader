shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D portrait : source_color, repeat_disable;
uniform vec3 skin : source_color;
uniform vec3 iris : source_color;
uniform vec3 hair : source_color;
uniform int part;
void fragment(){
	vec3 albedo = COLOR.rgb;
	if (part == 1) {
		// Roster projection in head-local mm. Only Oren's reduced tile ships.
		float x = UV.x;
		float y = UV.y;
		float r = abs(x);
		float z = COLOR.g * 260.0 - 130.0;
		float u = r*3.737705;
		float limit = 211.-63.*smoothstep(27.,82.,-y)-38.*smoothstep(69.,93.,-y);
		float excess = max(0.,u-limit+32.);
		u += 32.*(1.-exp(-excess/32.))-excess;
		float t = 1204.-139.*clamp((y+92.)/38.5,0.,1.)-91.*clamp((y+53.5)/18.5,0.,1.)-163.*clamp((y+35.)/35.,0.,1.)-176.*clamp(y/51.,0.,1.);
		float lid = (1.-smoothstep(16.,23.,abs(r-31.)))*smoothstep(51.,75.,z)*(1.-smoothstep(4.8,8.2,abs(y)));
		t = mix(t,(y>0.?787.:839.)-y*1.04,lid);
		vec2 st = vec2(311.+sign(x)*u,t-615.)/614.;
		float face = smoothstep(25.,65.,z)*(1.-smoothstep(51.,67.,r))*(1.-smoothstep(27.,50.,y))*smoothstep(-96.,-83.,y);
		face *= 1.-smoothstep(26.,47.,r)*smoothstep(58.,80.,-y);
		vec3 base = vec3(.636,.446,.34);
		albedo = mix(base,texture(portrait,st).rgb,face)*skin/vec3(.84,.63,.51)*(.75+.25*COLOR.r);
		float nape = (1.-smoothstep(-70.,-32.,z))*smoothstep(-81.,-41.,y);
		albedo = mix(albedo,hair*.69,nape);
	} else if (part == 2) {
		float eye = length(UV);
		albedo = mix(mix(vec3(.018),iris*.66,smoothstep(2.4,3.6,eye)),vec3(.43,.39,.36),smoothstep(5.4,6.4,eye));
	} else if (part == 3) {
		albedo = hair*COLOR.rgb*.87;
	} else {
		albedo = mix(COLOR.rgb,skin*vec3(.76,.72,.68),1.-COLOR.a);
	}
	ALBEDO = albedo;
	ROUGHNESS = part == 2 ? .31 : .79;
}

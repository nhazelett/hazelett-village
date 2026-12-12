shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 locks : source_color;
uniform vec3 skin : source_color;
uniform vec3 cloth : source_color;
uniform vec3 iris : source_color;
uniform float freckle;
uniform bool female;
uniform bool long_legs;
uniform bool shod;
varying vec3 rest;
void vertex(){
	rest = vec3(UV2, COLOR.r-.5);
}
float noise(vec2 cell){
	return fract(sin(dot(cell, vec2(12.9898,78.233))) * 43758.5453);
}
vec3 gamma_value(vec3 v){
	return OUTPUT_IS_SRGB?v:pow(max(v,vec3(0.)),vec3(.454545));
}
void fragment(){
	vec3 tex = gamma_value(texture(atlas,UV).rgb);
	float x = abs(rest.x);
	float y = rest.y;
	float z = rest.z;
	// Skip the buried shorts and legs. Both cuffs remain covered.
	if ((long_legs && y>.27 && y<.981) || (shod && y<.206)) {discard;}
	float lum = dot(tex,vec3(.3,.6,.1));
	float red = tex.r;
	float warmth = red - tex.b;

	float eye = length((vec2(x,y)-vec2(female?.034:.032,female?1.701:1.698))/vec2(.016,.009));
	float socket = step(.046,z) * (1.-smoothstep(.8,1.18,eye));
	float brow = smoothstep(1.704,1.72,y);
	float hair_area = max(smoothstep(1.735,1.776,y),smoothstep(1.592,1.67,y)*max(smoothstep(.039,.071,x),1.-smoothstep(-.043,-.008,z)));
	float hair = max(hair_area, brow * smoothstep(.013,.023,x)) * (1.-smoothstep(.34,.53,red)) * (1.-socket);
	float covered = (1.-smoothstep(.215,.4,red))*smoothstep(.54,.645,y)*(1.-smoothstep(1.49,1.56,y))*(1.-smoothstep(.205,.25,x));
	covered *= 1.-smoothstep(.047,.16,warmth);
	float body = smoothstep(.17,.48,red) * (1.-socket*.82);
	vec3 albedo = mix(tex*.88,tex*gamma_value(skin)/vec3(.946,.705,.596),body);
	float hair_luma = clamp(lum/(female?.226:.181),.14,1.88);
	albedo = mix(albedo, gamma_value(locks) * hair_luma * (1.-.38*brow*(1.-hair_area)),hair);
	albedo = mix(albedo,gamma_value(cloth)*clamp(lum/(female?.205:.115),.12,1.8),covered);
	float pupil = 1.-smoothstep(.27,.51,eye);
	albedo = mix(albedo, (.17+lum*1.58) * gamma_value(iris),socket*pupil*smoothstep(.062,.16,lum)*(1.-smoothstep(.4,.60,lum))*.91);
	if(freckle>0. && y>1.65 && y<1.69 && z>.033){
		vec2 pos = rest.xy*266.;
		vec2 cell = floor(pos);
		vec2 v = fract(pos)-vec2(.2+.6*noise(cell),.2+.6*noise(cell+8.));
		float spot = step(.73,noise(cell+1.)) * (1.-smoothstep(.11,.24,length(v)));
		float zone = 1.-smoothstep(.28,1.,length((vec2(x,y)-vec2(.037,1.679))/vec2(.035,.013)));
		albedo *= 1.-spot*zone*freckle*vec3(.24,.32,.37);
	}
	albedo = clamp(albedo,vec3(.001),vec3(1.));
	ALBEDO = OUTPUT_IS_SRGB?albedo:pow(albedo,vec3(2.2));
	ROUGHNESS = .81;
	SPECULAR = .23;
	NORMAL_MAP = texture(bump,UV).rgb;
	NORMAL_MAP_DEPTH = .29;
}

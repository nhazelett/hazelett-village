shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 locks : source_color;
uniform vec3 skin : source_color;
uniform vec3 cloth : source_color;
uniform vec3 iris : source_color;
uniform float freckle;
uniform vec4 pupils;
uniform int sculpt = -1;
uniform bool female;
uniform bool forge_marks;
uniform bool long_legs;
uniform bool dressed;
uniform bool work_shirt;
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
	// Cover only the continuous interior of both top patterns. Stay well
	// inside the neck, cuff and hem openings, even while the arms swing.
	if (dressed && y>1.066 && y<1.447 && x<.365) {discard;}
	// Each sleeve ends at a different point above the elbow.
	if (dressed && y>1.30 && x>.37 && x<(work_shirt ? .465 : (female ? .408 : .433))) {discard;}
	// Skip the buried shorts and legs. Both cuffs remain covered.
	if ((long_legs && y>.27 && y<.981) || (shod && y<.206)) {discard;}
	float lum = dot(tex,vec3(.3,.6,.1));
	float red = tex.r;
	float warmth = red - tex.b;
	
	vec2 center = rest.x < 0.0 ? pupils.xy : pupils.zw;
	float eye = length((vec2(x,y)-center)/vec2(.016,.009));
	float socket = step(.046,z) * (1.-smoothstep(.70,1.02,eye));
	float brow = smoothstep(1.704,1.72,y);
	float hair_area = max(smoothstep(1.735,1.776,y),smoothstep(1.592,1.67,y)*max(smoothstep(.039,.071,x),1.-smoothstep(-.043,-.008,z)));
	float hair = max(hair_area, brow * smoothstep(.013,.023,x)) * (1.-smoothstep(.34,.53,red)) * (1.-socket);
	float covered = (1.-smoothstep(.215,.4,red))*smoothstep(.54,.645,y)*(1.-smoothstep(1.49,1.56,y))*(1.-smoothstep(.205,.25,x));
	covered *= 1.-smoothstep(.047,.16,warmth);
	// Restrict eye whitening to the low-chroma sclera. An elliptical
	// untinted area would paint a pale ring around darker complexions.
	float white = (1.-smoothstep(.12,.28,warmth))*smoothstep(.39,.70,lum);
	float body = smoothstep(.15,.44,red) * (1.-socket*white*.97);
	vec3 calibration = vec3(.946,.705,.596);
	if (sculpt==1) calibration = female ? vec3(.920,.638,.506) : vec3(.946,.674,.567);
	if (sculpt==2) calibration = female ? vec3(.939,.647,.518) : vec3(.91,.649,.535);
	vec3 albedo = mix(tex*.94,tex*gamma_value(skin)/calibration,body);
	float y_neck = female?1.57335:1.56235;
	float seam = 1.-smoothstep(.0,.019,abs(y-y_neck));
	albedo = mix(albedo,gamma_value(skin)*vec3(.91,.88,.87),seam*.96);
	float hair_luma = clamp(lum/(female?.226:.181),.14,1.88);
	albedo = mix(albedo, gamma_value(locks) * hair_luma * (1.-.38*brow*(1.-hair_area)),hair);
	albedo = mix(albedo,gamma_value(cloth)*clamp(lum/(female?.205:.115),.12,1.8),covered);
	float pupil = 1.-smoothstep(.32,.55,eye);
	albedo = mix(albedo, (.18+lum*1.62) * gamma_value(iris),socket*pupil*smoothstep(.062,.16,lum)*(1.-smoothstep(.4,.60,lum))*.91);
	if(freckle>0. && y>1.65 && y<1.69 && z>.033){
		vec2 pos = rest.xy*266.;
		vec2 cell = floor(pos);
		vec2 v = fract(pos)-vec2(.2+.6*noise(cell),.2+.6*noise(cell+8.));
		float spot = step(.73,noise(cell+1.)) * (1.-smoothstep(.11,.24,length(v)));
		float zone = 1.-smoothstep(.28,1.,length((vec2(x,y)-vec2(.037,1.679))/vec2(.035,.013)));
		albedo *= 1.-spot*zone*freckle*vec3(.24,.32,.37);
	}
	if (forge_marks && z>.035) {
		vec2 q = (vec2(x,y)-vec2(.046,1.671))*1000.;
		q.y -= q.x*.28;
		float diamond = abs(q.x)+.77*abs(q.y);
		float wing = abs(q.y-abs(q.x)+10.);
		float ink = max(1.-smoothstep(4.,5.5,diamond),(1.-smoothstep(.9,1.8,wing))*(1.-smoothstep(7.,9.,abs(q.x))));
		albedo = mix(albedo,vec3(.44,.18,.096),ink*.92);
		albedo = mix(albedo,vec3(1.,.76,.31),1.-smoothstep(1.6,2.8,diamond));
	}
	albedo = clamp(albedo,vec3(.001),vec3(1.));
	ALBEDO = OUTPUT_IS_SRGB?albedo:pow(albedo,vec3(2.2));
	ROUGHNESS = .81;
	SPECULAR = .23;
	NORMAL_MAP = texture(bump,UV).rgb;
	NORMAL_MAP_DEPTH = .15;
}

// Soft, broad falloff at the terminator for portrait lighting.
void light(){
	float wrap = .23;
	float diffuse = max(0.,(dot(NORMAL,LIGHT)+wrap)/(1.+wrap));
	vec3 trans = mix(vec3(1.0,.86,.82),vec3(1.),smoothstep(.00,.42,diffuse));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * diffuse * trans / PI;
	float gleam = pow(max(0.,dot(NORMAL,normalize(LIGHT+VIEW))),19.);
	SPECULAR_LIGHT += .028 * LIGHT_COLOR * ATTENUATION * gleam / PI;
}

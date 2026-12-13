shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 dye : source_color;
uniform bool leather = false;
uniform bool forge = false;
uniform vec3 edging : source_color;
varying vec3 rest;

void vertex() {
	rest = vec3(UV,UV2.x);
}

float fleck(vec2 p) {
	vec3 k = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	k += dot(k,k.yzx + 33.33);
	return fract((k.x + k.y)*k.z);
}

float fibers(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(fleck(cell),fleck(cell+vec2(1,0)),t.x),
	           mix(fleck(cell+vec2(0,1)),fleck(cell+vec2(1,1)),t.x),t.y);
}

void fragment() {
	// Bind-space material coordinates prevent the grain sliding over the folds.
	vec2 p = vec2(rest.x+.59*rest.z,rest.y-.42*rest.z);
	float broad = fibers(p*26.)-.5;
	float coarse = fibers(p*93.)-.5;
	float detail = 1.-smoothstep(.0009,.004,max(fwidth(p).x,fwidth(p).y));
	float threads = fibers(p*425.)-.5;
	float twill = sin((p.x+p.y)*1580.)*cos((p.x-p.y)*1170.);
	float grain = leather ? threads*.16 : threads*.1+twill*.038;
	float shade = 1.+broad*.065+coarse*.07+grain*detail;
	ALBEDO = dye * COLOR.rgb * shade;
	if (forge) {
		float x = abs(rest.x);
		float y = rest.y;
		float seam = y - 1.362 - .45*x;
		float panel = smoothstep(-.003,.003,seam);
		vec3 hide = vec3(.095,.038,.017);
		if (OUTPUT_IS_SRGB) { hide = vec3(.34,.20,.12); }
		float line = 1.-smoothstep(.002,.005,abs(seam+.011));
		float piping = 1.-smoothstep(.003,.006,abs(x-.044));
		float studs = 1.-smoothstep(.004,.007,length(vec2(x-.065,mod(y+.015,.063)-.0315)));
		float braid = 1.-smoothstep(.003,.006,abs(y-1.106-.018*abs(fract(x*16.)*2.-1.)));
		vec3 ground = mix(dye,hide,max(panel,1.-smoothstep(.034,.04,x)));
		ALBEDO = mix(ground,edging,max(max(piping,studs),max(line,braid))) * shade * COLOR.rgb;
	}
	ROUGHNESS = (leather ? .57 : .85)+.08*coarse;
	SPECULAR = leather ? .36 : .19;
}

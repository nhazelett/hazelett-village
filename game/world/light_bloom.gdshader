shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;
uniform float age=0.0;
uniform float seed=0.0;
float rand(vec2 p){
	vec3 r = fract(p.xyx * vec3(0.137,0.133,0.109));
	r += dot(r, r.zyx + 17.71);
	return fract((r.x + r.y) * r.z);
}
float noise(vec2 p){
	vec2 k=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(rand(k),rand(k+vec2(1.,0.)),f.x),mix(rand(k+vec2(0.,1.)),rand(k+vec2(1.)),f.x),f.y);
}
void fragment(){
	vec2 p=UV*2.-1.;
	p.x-= 0.16*age;
	p.y*=1.12;
	float radius=length(p);
	vec2 q=p/(0.55+age*0.83);
	float curl=1.7*age-0.35*radius+seed;
	q=mat2(vec2(cos(curl),sin(curl)),vec2(-sin(curl),cos(curl)))*q;
	q+=vec2(seed,-0.55*age);
	float shape=noise(q*3.5);
	float flakes=noise(q*8.9+2.2*shape);
	float wisps=noise(q*21.7+shape*2.9);
	float detail=0.49*shape + 0.34*flakes + 0.17*wisps;
	float r=radius+1.22*(detail-0.53);
	float core=1.-smoothstep(0.02,0.34,r+0.8*age);
	float reach=0.32+0.19*sin(age*3.14);
	float destroy=age*age*1.28;
	float smear=1.-smoothstep(reach-0.12,reach+0.06,r+destroy);
	float edge=1.-smoothstep(0.02,0.086,abs(r+destroy-reach));
	float haze=(1.-smoothstep(0.1,0.81,r))*0.42;
	float fog=max(smear*0.88,max(haze,edge*0.61));
	vec3 deep=vec3(0.006,0.48,0.117);
	vec3 leaf=mix(deep,vec3(0.13,1.0,0.38),smoothstep(0.15,0.45,detail)+0.12);
	vec3 bloom=mix(leaf, vec3(0.70,1.0,0.788),0.56*edge+0.35*wisps);
	ALBEDO=mix(bloom,vec3(1.,1.,0.90),core);
	ALPHA=clamp(max(fog,core)*(1.-smoothstep(0.22,0.89,age))*(1.-smoothstep(0.82,0.99,radius)),0.,1.);
}

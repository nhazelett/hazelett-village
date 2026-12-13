shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

uniform float opacity = 1.0;

float hash12(vec2 point) {
	vec3 v = fract(point.xyx * vec3(0.1031,0.1030,0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}
float grain(vec2 p) {
	vec2 k = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash12(k),hash12(k + vec2(1,0)),f.x),
		mix(hash12(k + vec2(0,1)),hash12(k + vec2(1,1)),f.x),f.y);
}
float stripe(float y,float mid,float width) {
	return 1.0-smoothstep(width*0.32,width+max(0.001,fwidth(y)*0.42),abs(y-mid));
}
void fragment(){
	float age = clamp(UV.x,0.0,1.0);
	float v = UV.y;
	float len = UV2.x;
	float force = UV2.y;
	float ribbon = grain(vec2(len*3.8, v*4.2));
	float drift = 0.017*sin(len*7.0+2.1)+0.024*(ribbon-0.5);
	float a = v + drift;
	float rough = grain(vec2(len*13.0,a*122.0));
	float streak = grain(vec2(len*3.4,a*48.0));
	float dust = grain(vec2(len*8.7,a*39.0));
	float broken = mix(streak,rough,0.3);
	float amount = clamp((1.0-age)*force,0.0,1.0);
	float body = smoothstep(0.01,0.48,amount);
	float tail = smoothstep(0.09,0.38,amount + 0.28*(rough-0.5));
	float center = 0.70 + (streak-0.5)*0.025;
	float width = (0.022 + force*0.040) * (0.25+0.75*body) * (0.65+0.52*broken);
	float ivory = stripe(a,center,width);
	float glaze = stripe(a,center-0.008,width*2.55);
	float cut = smoothstep(0.04,0.26,amount + 0.57*(broken-0.5));
	float hairs = stripe(a,0.794+0.014*sin(len*4.0),0.012)
		+ stripe(a,0.628 - 0.032*sin(len*4.0+1.3),0.018)
		+ stripe(a,0.555 + 0.035*sin(len*4.4),0.009);
	float veil = smoothstep(0.04,0.64,a) * (1.0-smoothstep(0.66,0.84,a));
	float wash = smoothstep(0.39,0.85,broken + (ribbon-0.5)*0.60)*veil;
	float fiber = smoothstep(0.55,0.76,broken + dust*0.12) * (1.0-smoothstep(0.08,0.36,abs(a-0.55)));
	float outside = stripe(a,0.90-0.04*sin(4.2*len+1.1),0.008)*smoothstep(0.40,0.7,dust);
	float disintegrate = smoothstep(0.42,0.92,age) * 0.6;
	float torn = smoothstep(0.12,0.40,broken+0.42-disintegrate);
	float white = max(ivory*cut*torn, hairs*smoothstep(0.28,0.64,broken));
	float green = max(0.62*glaze, max(wash*0.88,fiber*0.92));
	float mist = (1.0-smoothstep(0.03,0.27,abs(a-0.68)))*0.22;
	float quill = stripe(a,0.41+0.078*sin(5.0*len + 1.0)+0.09*age,0.009)
		+ stripe(a,0.34-0.041*cos(5.6*len)+0.14*age,0.006)
		+ stripe(a,0.57-0.132*sin(4.9*len)-0.06*age,0.012);
	float sparks = smoothstep(0.54,0.68,broken+0.28*(ribbon-0.4)) * min(1.0,quill);
	white = max(white, sparks*0.86);
	green = max(green*torn,sparks);
	float alpha = max(max(white*tail,green*body),max(mist*body,outside*tail));
	vec3 jade = mix(vec3(0.012,0.32,0.20),vec3(0.075,1.0,0.36),min(1.0,glaze+0.85*wash+fiber));
	vec3 paint = mix(jade,vec3(0.95,1.0,0.96),clamp(white+ivory*0.52,0.0,1.0));
	ALBEDO=paint;
	ALPHA = opacity * clamp(alpha,0.0,1.0);
}

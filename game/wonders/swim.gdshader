shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform bool young = false;
uniform float seconds = 0.0;

// Rotate around a local joint rather than stretching the silhouette.
vec2 swing(vec2 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(c*p.x - s*p.y, s*p.x + c*p.y);
}

vec3 swim(vec3 p, float beat) {
	float x = abs(p.x);
	float side = sign(p.x);
	// Each flipper folds outward from its own shoulder. The wing tips
	// follow the leading edge. Exclude the calf's unusually wide flukes.
	float root = young ? 0.326 : 0.186;
	float arm = max(0.0, x - root);
	float fin = smoothstep(0.0, 0.105, arm) * smoothstep(-0.58,-0.38,p.z);
	float hinge = young ? -0.145 : -0.035;
	float sweep = (young ? 0.73 : 0.55) * sin(beat - arm*1.55 + p.z*0.85 + side*0.18)
		+ 0.10 * sin(beat*0.5 + side);
	vec2 wing = swing(vec2(arm, p.y - hinge), sweep);
	p.xy = mix(p.xy, vec2(side*(root + wing.x), hinge + wing.y), fin);
	// Successive spine joints carry the power stroke back to the flukes.
	// Uncurl the raised tail in the resting mesh before adding its stroke.
	float back = -p.z;
	float bend = (young ? 0.33 : 0.28) * sin(beat + 0.48);
	float joint = young ? 0.29 : 0.10;
	float tail = (1.0 - fin) * smoothstep(joint - 0.14, joint + 0.16, back);
	vec2 q = vec2(back, p.y);
	vec2 fluke = vec2(0.69, young ? 0.0 : 0.056);
	q = fluke + swing(q - fluke, smoothstep(0.58, 0.80, back) * (0.41*sin(beat - 1.30) - 0.26));
	vec2 peduncle = vec2(0.486, young ? -0.08 : -0.02);
	q = peduncle + swing(q - peduncle, smoothstep(0.35,0.61,back) * (0.40*sin(beat - 0.33) - 0.34));
	vec2 pivot = vec2(joint, 0.0);
	q = pivot + swing(q - pivot, bend);
	p.zy = mix(p.zy, vec2(-q.x,q.y), tail);
	p.x += tail * back*back * 0.055 * sin(beat*0.50 - back*1.7);
	return p;
}

void vertex() {
	float beat = young ? seconds*1.82 + 0.41*sin(seconds*0.69) : seconds*0.95 + 0.30*sin(seconds*0.41);
	// A short coast at the shoulder. Each one eases out of a stroke in
	// turn. Keep the phase continuous on both sides of the exchange.
	beat -= young ? 2.75 * smoothstep(43.25, 47.0, seconds) : 1.55 * smoothstep(40.0, 45.0, seconds);
	vec3 v = swim(VERTEX, beat);
	// Transport normals with the bending surface so light tracks each fin.
	vec3 tx = swim(VERTEX + 0.002*TANGENT, beat) - v;
	vec3 ty = swim(VERTEX + 0.002*BINORMAL, beat) - v;
	vec3 n = normalize(cross(tx,ty));
	NORMAL = dot(cross(TANGENT,BINORMAL),NORMAL) < 0.0 ? -n : n;
	VERTEX = v;
}

void fragment() {
	vec3 color = texture(skin,UV).rgb;
	ALBEDO = color;
	ROUGHNESS = 0.83;
	SPECULAR = 0.24;
	float edge = pow(1.0 - abs(dot(normalize(NORMAL),VIEW)), 3.0);
	EMISSION = color * 0.14 + vec3(0.24,0.41,0.52) * edge * 0.28;
}

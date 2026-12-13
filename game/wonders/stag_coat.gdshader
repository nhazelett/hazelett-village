shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Sample the original markings as a mask in the texture's native range.
uniform sampler2D skin : filter_linear_mipmap_anisotropic;
uniform float seconds;
uniform float presence = 1.0;

float seed(vec3 cell) {
	vec3 n = fract(cell * vec3(0.1031,0.11369,0.13787));
	n += dot(n, n.yzx + 19.19);
	return fract((n.x + n.y) * n.z);
}

void fragment() {
	vec3 p = COLOR.rgb * vec3(2.0,2.2,2.0) - vec3(1.0,0.0,1.0);
	float x = abs(p.x);
	float fire = 0.0;
	if (presence < 1.0) {
		// A broken, rising front. The last points of light are the tines.
		vec3 cloud = p * 67.0 + sin(p.zyx*29.0 + p.yxz*18.0);
		vec3 local = fract(cloud) - 0.5;
		float grain = 0.12 * seed(floor(cloud)) + 0.13 * dot(local,local);
		float wave = sin(p.z*15.0 + p.x*4.0) * sin(p.y*13.0 + p.x*7.0);
		float left = presence - (0.70 * (1.0 - COLOR.g) + 0.04 * wave + 0.04 + grain);
		if (left <= 0.0) {
			discard;
		}
		fire = (1.0 - smoothstep(0.0, 0.045, left)) * smoothstep(0.0, 0.08, 1.0 - presence);
	}

	float value = dot(texture(skin, UV).rgb, vec3(0.38,0.49,0.13));
	float rim = pow(max(0.0, 1.0 - abs(dot(NORMAL,VIEW))), 2.5);
	float tone = smoothstep(0.08, 0.57, value);
	vec3 coat = mix(vec3(0.53,0.60,0.73), vec3(1.0,0.97,0.84), tone);
	// Retain the painted eyes, nostrils, mouth line and dark hoof tips.
	float face = smoothstep(0.78,0.85,p.z) + smoothstep(0.06,0.10,x)
		* smoothstep(0.62,0.67,p.z) * smoothstep(1.42,1.46,p.y);
	float dark = max(1.0 - smoothstep(0.05,0.13,p.y),
		min(face,1.0) * (1.0 - smoothstep(0.13,0.27,value)));
	vec3 fur = mix(coat, vec3(0.043,0.035,0.065) + value * 0.6, dark);
	vec3 light = (coat * 0.32 + vec3(0.29,0.49,0.62) * rim) * (1.0 - dark);

	// Small, unevenly spaced points of light on the shoulders and flanks.
	vec2 grid_pos = p.zy * vec2(9.0,11.0);
	vec3 cell = vec3(floor(grid_pos),sign(p.x));
	float h = seed(cell);
	vec2 center = vec2(h,seed(cell.yzx + 3.1)) * 0.6 + 0.2;
	float fleck = 1.0 - smoothstep(0.035,0.13,length(fract(grid_pos) - center));
	fleck *= smoothstep(0.13,0.20,x) * smoothstep(0.72,0.90,p.y) * step(0.39,h);
	light += vec3(0.69,0.95,1.0) * fleck * (0.81 + 0.19 * sin(seconds * 2.1 + h * 16.0));

	float base = 1.56 + 0.075 * smoothstep(0.12,0.26,x) + 0.04 * (1.0 - smoothstep(0.02,0.08,x));
	float antler = smoothstep(base - 0.014, base + 0.018, p.y);
	float tip = smoothstep(1.75,2.14,p.y);
	vec3 amber = vec3(1.0,0.60,0.15);
	vec3 mint = vec3(0.23,1.0,0.90);
	vec3 gold = mix(amber, mint, tip);
	float pulse = 0.5 + 0.5 * sin(p.y*12.0 + x*4.0 - seconds*2.1);
	vec3 glow = gold * (0.74 + tone*0.34 + pulse*0.18) + vec3(0.38,0.34,0.26) * rim;
	ALBEDO = mix(fur, gold * 0.28, antler);
	ROUGHNESS = mix(0.83, 0.27, dark);
	SPECULAR = mix(0.23, 0.62, dark);
	EMISSION = mix(light, glow, antler) + fire * mix(amber, mint, 0.55 + 0.45 * tip);
}

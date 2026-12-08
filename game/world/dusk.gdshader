shader_type sky;

void sky() {
	float height = max(EYEDIR.y, 0.0);
	float sunset = pow(max(dot(normalize(vec3(-0.48, 0.03, -0.88)), EYEDIR), 0.0), 4.0);
	vec3 horizon = mix(vec3(0.52, 0.47, 0.58), vec3(0.90, 0.57, 0.53), sunset);
	vec3 zenith = vec3(0.19, 0.20, 0.34);
	vec3 base = mix(horizon, zenith, smoothstep(0.0, 0.68, height));
	float wave = sin(EYEDIR.x * 17.0 + EYEDIR.z * 9.0) * 0.011
			+ sin(EYEDIR.x * 39.0 - EYEDIR.z * 21.0) * 0.007;
	float streak = (1.0 - smoothstep(0.008, 0.040, abs(height - 0.13 - wave))) * sunset;
	COLOR = base + streak * vec3(0.075, 0.032, 0.026);
}

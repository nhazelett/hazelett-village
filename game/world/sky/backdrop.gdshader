shader_type spatial;
// Far mountains and clouds: keep their facets but fade into the sky's own horizon color
// (aerial perspective) instead of the flat world fog. Driven by sky_driver.gd.
render_mode fog_disabled, specular_disabled, cull_disabled;

uniform vec3 haze : source_color = vec3(0.55, 0.48, 0.62);
uniform float haze_near = 0.0;
uniform float haze_far = 330.0;
uniform float haze_max = 0.72;
uniform float glow = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float valley_mist = 0.55;
uniform vec3 valley_fog : source_color = vec3(.42,.43,.55);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = COLOR.rgb * COLOR.rgb * tint;
	float d = length(world_pos - CAMERA_POSITION_WORLD);
	float h = smoothstep(haze_near, haze_far, d) * haze_max;
	h = clamp(h + (1.0 - smoothstep(-2.0, 14.0, world_pos.y)) * valley_mist * smoothstep(40.0, 110.0, d), 0.0, 0.95);
	ALBEDO = base * (1.0 - h);
	EMISSION = haze * h + base * glow;
	float foot = valley_mist * 1.8 * (1.0 - smoothstep(0.0, 100.0, world_pos.y));
	ALBEDO *= 1.0 - foot;
	EMISSION = mix(EMISSION, valley_fog, foot);
	ROUGHNESS = 1.0;
}

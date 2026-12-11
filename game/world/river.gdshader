shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	float wave = sin(world.z*2.4 + TIME*1.8 + sin(world.x*2.9)) * .5+.5;
	float glint = smoothstep(.91,1.0,wave) * (.5+.5*sin(world.x*4.8+world.z*.3));
	vec3 deep = mix(vec3(.044,.19,.20),vec3(.17,.35,.32),COLOR.r);
	ALBEDO = deep + vec3(.09,.13,.12)*glint;
	ROUGHNESS = .32;
	SPECULAR = .65;
	ALPHA = mix(.82,.56,COLOR.r);
}

